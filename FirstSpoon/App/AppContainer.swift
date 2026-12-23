import Foundation
import Observation
import FirstSpoonCore

enum RootGraph { case auth, onboarding, preparation, main }

/// Ручной DI: один граф зависимостей на процесс (как `AppContainer` в Android).
@MainActor @Observable
final class AppContainer {
    @ObservationIgnored let tokens: TokenStore
    let session: SessionManager
    var assistant: AssistantPresentation?
    var handoff: FeedingHandoff?
    var returnHome = UUID()
    let plus = PlusStore()
    @ObservationIgnored let db: AppDatabase
    @ObservationIgnored let photos: PhotoStore
    @ObservationIgnored let api: ApiClient
    let auth: AuthRepository
    let catalog: CatalogRepository
    let activeChildStore: ActiveChildStore
    let diary: DiaryRepository
    private(set) var diarySync: DiarySync?
    let onboarding: OnboardingStore
    let recommendations: RecommendationRepository
    let reminderSettings: ReminderSettings
    /// Запрещён ли приложению доступ к сети (блокирующий экран).
    let networkAccess = NetworkAccessMonitor()
    @ObservationIgnored private(set) var reminders: ReminderScheduler!

    init(db: AppDatabase? = nil, defaults: UserDefaults = .standard, tokens: TokenStore = TokenStore()) {
        // Keychain переживает удаление приложения, UserDefaults — нет: на свежей установке старую сессию забываем.
        if !defaults.bool(forKey: "installed") {
            tokens.clear()
            defaults.set(true, forKey: "installed")
        }
        self.tokens = tokens
        self.db = db ?? (try! AppDatabase.makeShared())
        photos = PhotoStore()
        // Файлы фото без ссылки в БД — брошенные черновики (приложение закрыли посреди редактирования).
        // Если чтение хотя бы одной ссылки не удалось, оставляем все файлы до следующего запуска.
        if let references = try? self.db.referencedPhotos() { photos.retainOnly(references) }
        session = SessionManager(tokens: tokens)
        api = ApiClient(tokens: tokens)
        auth = AuthRepository(api: api, tokens: tokens, session: session, db: self.db, photos: photos, defaults: defaults)
        let productCatalog = CatalogRepository(db: self.db, photos: photos)
        catalog = productCatalog
        activeChildStore = ActiveChildStore(defaults: defaults)
        diary = DiaryRepository(db: self.db, activeStore: activeChildStore, photos: photos) { id in
            productCatalog.catalog.productsById[id]
        }
        productCatalog.didDeleteProduct = { [weak diary] in diary?.reload() }
        onboarding = OnboardingStore(defaults: defaults)
        recommendations = RecommendationRepository(diary: diary, catalog: catalog)
        reminderSettings = ReminderSettings(defaults: defaults)
        reminders = ReminderScheduler(settings: reminderSettings, onboarding: onboarding, diary: diary, catalog: catalog,
                                      accountStarted: { [unowned self] in self.accountStarted })

        if PilotFeatures.enabled {
            diarySync = DiarySync(db: self.db, api: api, tokens: tokens, plus: plus, restored: { [weak self] in
                self?.onboarding.set(true)
            }, changed: { [weak self] in
                self?.catalog.reload()
                self?.diary.reload()
            })
        }

        if let snapshot = tokens.plusSnapshot { plus.apply(snapshot, restored: true) }
        auth.profileChanged = { [weak self] profile in
            self?.tokens.plusSnapshot = profile
            self?.plus.apply(profile)
        }
        auth.onUserDataCleared = { [unowned self] in
            recommendations.resetSkips()
            assistant = nil
            plus.apply(nil)
            catalog.reload()
            diary.reload()
        }
        api.onSessionInvalid = { [unowned self] reason in
            switch reason {
            case .accountDeleted: auth.logout()
            // Данные остаются: гостю — новый анонимный аккаунт, с email — экран входа.
            case .refreshFailed: Task { await self.auth.onRefreshFailed() }
            }
        }
        // Гость, у которого при «Продолжить» не было сети: создаём анонимный аккаунт сейчас.
        #if DEBUG
        // Демо-данные для скриншотов: `-demo_data YES -debug_offline YES` на чистой установке.
        DemoData.seedIfRequested(self, defaults: defaults)
        #endif
        Task { await auth.ensureAnonymous() }
    }

    /// Пользователь начал пользоваться приложением: вошёл по email или нажал «Продолжить» (гость).
    var accountStarted: Bool {
        if auth.backToWelcome { return false }
        if case .loggedIn = session.state { return true }
        return auth.guest
    }

    /// «Назад» на первом шаге онбординга: только для гостя (без почты) при первом знакомстве — детей ещё нет.
    /// При повторном онбординге и у аккаунта с почтой возвращаться на приветствие незачем.
    var canReturnToWelcome: Bool { auth.isAnonymous && !onboarding.done && diary.children.isEmpty }

    /// Какой корневой граф показывать: вход → онбординг ребёнка → приложение.
    /// Экраны не делают переходов после входа/выхода/онбординга — граф выбирается только здесь.
    var rootGraph: RootGraph {
        if !accountStarted { return .auth }
        if !onboarding.done || diary.children.isEmpty { return .onboarding }
        if onboarding.preparation != nil { return .preparation }
        return .main
    }
}
