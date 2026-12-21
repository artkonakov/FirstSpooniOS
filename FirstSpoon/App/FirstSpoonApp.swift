import SwiftUI
import UserNotifications
import FirstSpoonCore

@main
struct FirstSpoonApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var container = AppContainer()
    @AppStorage("app_theme") private var theme = AppearanceMode.system

    init() { SystemBars.configure() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(container)
                .tint(AppColors.primary)
                .preferredColorScheme(theme.colorScheme)
        }
        .backgroundTask(.appRefresh(DiarySync.backgroundIdentifier)) {
            await container.diarySync?.refresh()
            await container.diarySync?.scheduleBackground()
        }
    }
}

/// Уведомления показываем и когда приложение открыто.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Аналитика: AppMetrica (ключ общий с Android) + лог в debug. Каталог событий и правила — docs/analytics.md.
        var trackers: [AnalyticsTracker] = []
        if let appMetrica = AppMetricaTracker.activate() { trackers.append(appMetrica) }
        #if DEBUG
        trackers.append(LogTracker())
        #endif
        Analytics.install(trackers)
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        let kind = request.identifier
        let child = request.content.userInfo["child"] as? String
        let product = request.content.userInfo["product_id"] as? String
        await MainActor.run {
            ReminderInbox.shared.observe(response.notification)
            if kind == "onboarding" { Analytics.track(.reminderOpenedOnboarding) }
            if let reminder = ReminderKind(rawValue: kind) { Analytics.track(.reminderOpened(kind: reminder.rawValue.lowercased())) }
            ReminderInbox.shared.pending = .init(kind: kind, child: child, product: product)
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        await MainActor.run { ReminderInbox.shared.observe(notification) }
        return [.banner, .sound]
    }
}

/// Корень: граф выбирается только `AppContainer.rootGraph` (вход → онбординг → приложение).
struct RootView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Group {
                switch app.rootGraph {
                case .auth: AuthFlow()
                case .onboarding:
                    if let sync = app.diarySync {
                        OnboardingFlow().modifier(RestoreDiaryPrompt(sync: sync))
                    } else {
                        OnboardingFlow()
                    }
                case .preparation, .main:
                    MainTransition(preparing: app.rootGraph == .preparation)
                }
            }
            // iPad: приложение — колонка удобной ширины по центру, а не карточки на всю ширину 13".
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .background(AppColors.background.ignoresSafeArea())
            // Блокирующий экран поверх всего — только при запрете сети для приложения (не авиарежим, не сбой сети).
            if app.networkAccess.blocked {
                NetworkBlockedView().transition(.opacity).zIndex(1)
            }
        }
        .sheet(isPresented: Binding(get: { app.assistant == nil && app.plus.presented },
                                    set: { app.plus.presented = $0 })) {
            if app.plus.visible { PlusSheet() }
        }

        .animation(.easeInOut(duration: 0.2), value: app.networkAccess.blocked)
        // Подготовка и вкладки — один экран для корневой анимации.
        .animation(.easeInOut(duration: 0.25), value: app.rootGraph == .preparation ? .main : app.rootGraph)
        // Пересчёт напоминаний на любое изменение данных и настроек.
        .onChange(of: app.catalog.catalog.products) { app.reminders.refresh(); app.diarySync?.schedule() }
        .onChange(of: app.diary.version) { app.reminders.refresh(); app.diarySync?.schedule() }
        .task(id: app.session.state) {
            if case .loggedIn = app.session.state { await app.auth.refreshProfile() }
            else { app.plus.apply(nil) }
            await app.diarySync?.refresh()
        }
        .onChange(of: app.reminderSettings.enabled) { app.reminders.refresh() }
        .onChange(of: app.rootGraph) { if app.rootGraph != .onboarding { app.reminders.cancelDraftReminder() }
            if app.rootGraph != .main {
                ReminderInbox.shared.protectedStacks.removeAll()
                ReminderInbox.shared.pending = nil
            } }
        .onChange(of: app.onboarding.done) { app.reminders.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            app.diary.reload()
            app.reminders.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { @MainActor in
                    for notification in await UNUserNotificationCenter.current().deliveredNotifications() {
                        ReminderInbox.shared.observe(notification)
                    }
                }
                if app.rootGraph == .main { app.diary.reload() }
                if app.accountStarted { Task { await app.auth.refreshProfile() } }
                app.reminders.refresh()
                app.networkAccess.refresh()
                app.diarySync?.schedule()
            }
            if phase == .background { app.diarySync?.scheduleBackground() }
        }
    }
}

/// Вкладки создаём под непрозрачным экраном после его появления.
/// К сроку достаточно убрать верхний слой, сохранив тот же TabView.
private struct MainTransition: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var mounted = false
    let preparing: Bool

    var body: some View {
        ZStack {
            if mounted || !preparing {
                MainFlow()
                    .environment(\.mainVisible, !preparing)
                    .allowsHitTesting(!preparing)
                    .accessibilityHidden(preparing)
            }
            if preparing {
                OnboardingPreparationView()
                    .transition(.identity)
                    .task {
                        // Дать завершиться переходу с последнего вопроса.
                        do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                        mounted = true
                    }
                    .task(id: scenePhase) {
                        if scenePhase == .active { await app.onboarding.prepare(plus: app.plus) }
                    }
            }
        }
    }
}
