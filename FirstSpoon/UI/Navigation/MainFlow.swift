import SwiftUI
import FirstSpoonCore

/// Экраны, которые открываются поверх вкладки (push в стек этой вкладки).
enum Route: Hashable {
    case product(String)
    case recipe(String)
    case recipeMeal(recipeId: String?, childId: String?, entryId: String?)
    /// Новая проба (`entryId` = nil, можно с продуктом) или редактирование.
    case entry(entryId: String?, productId: String?, source: String = "other")
    case customProduct(query: String)
    case editCustomProduct(String)
    case child(String?)
    case settings
    case devices
    case stats, category(String), preparation
    case readiness
    case guides, article(String)
    case assistantTrial(AssistantTrial)
    case linkEmail
    case authCode(AuthViewModel)
}

/// Стек навигации одной вкладки.
@MainActor @Observable
final class Navigator {
    let id = UUID()
    // MainFlow наблюдает только за наличием черновика. Обычный push не должен
    // перестраивать все вкладки из-за чтения path в обработчике уведомлений.
    private(set) var protectsDraft = false
    var path: [Route] = [] {
        didSet {
            let protected = path.contains { route in
                switch route {
                case .entry, .assistantTrial, .recipeMeal, .child, .customProduct, .editCustomProduct, .readiness, .linkEmail, .authCode: return true
                default: return false
                }
            }
            if protected != protectsDraft { protectsDraft = protected }
        }
    }
    func open(_ r: Route) { path.append(r) }
    func back() { if !path.isEmpty { path.removeLast() } }
}

extension EnvironmentValues {
    /// Вкладки уже построены, но до окончания подготовки их ещё не видит родитель.
    @Entry var mainVisible = true
}

private enum Tab: Hashable { case home, diary, products, recipes, profile }

/// Основной граф — стандартный iOS: системный `TabView`, у каждой вкладки свой `NavigationStack` (`TabStack`).
/// Заголовок, кнопки навбара и поиск задаёт сам экран; таб-бар виден и на вложенных экранах.
/// Переключение вкладок сохраняет стек каждой (решение пользователя 2026-11-19, «вариант 1»).
struct MainFlow: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.mainVisible) private var mainVisible

    private func handleTap() {
        guard mainVisible else { return }
        let inbox = ReminderInbox.shared
        guard app.assistant == nil, let tap = inbox.pending, !inbox.editing, !home.protectsDraft, inbox.protectedStacks.isEmpty, !app.plus.presented, app.handoff == nil else { return }
        inbox.pending = nil
        app.diary.reload()
        tab = .home
        home.path = []
        guard app.reminderSettings.enabled else { return }
        if let id = tap.child, tap.kind == "six_month:" + id {
            guard let child = app.diary.children.first(where: { $0.id == id }),
                  child.profile.answers["born_at_term"] == "yes", child.profile.feedingReadiness == "too_early",
                  child.profile.answers["six_month_reminder"] != "false", child.birthDate?.plusMonths(6) == .today(),
                  !app.diary.hasTriedFoods(id) else { return }
            app.diary.selectChild(id)
        }
        let destination = ReminderDestination.resolve(kind: tap.kind, childID: tap.child, productID: tap.product,
            active: app.diary.activeChild, recommendation: app.recommendations.result?.recommendation, today: .today(), due: app.reminders.plan(due: true))
        switch destination {
        case .home: break
        case .newEntry: home.open(.entry(entryId: nil, productId: nil, source: "reminder"))
        case .readiness:
            Analytics.track(.readinessOpened(source: "notification"))
            home.open(.readiness)
        case .product(let product):
            if app.catalog.catalog.productsById[product] != nil { home.open(.product(product)) }
        }
    }

    @State private var home = Navigator()
    @State private var tab = MainFlow.initialTab
    @State private var catalogState = CatalogViewState()

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $home.path) { HomeView().withAssistant().routes() }
                .environment(home)
                .tabItem { Label(L.s("tab_home"), image: "ic_tab_home") }
                .tag(Tab.home)
            TabStack { DiaryView() }
                .tabItem { Label(L.s("tab_diary"), image: "ic_tab_diary") }
                .tag(Tab.diary)
            TabStack(initialPath: MainFlow.initialProductsPath) { ProductsTab(state: catalogState) }
                .tabItem { Label(L.s("tab_products"), image: "ic_tab_products") }
                .tag(Tab.products)
            TabStack(initialPath: MainFlow.initialRecipesPath, onRecipeLogged: { tab = .diary }) {
                RecipesView(onOpenProducts: { tab = .products }, onOpenHome: { tab = .home })
            }
            .tabItem { Label(L.s("tab_recipes"), image: "ic_document") }
            .tag(Tab.recipes)
            TabStack { ProfileView() }
                .tabItem { Label(L.s("tab_profile"), image: "ic_tab_profile") }
                .tag(Tab.profile)
        }
        .tint(AppColors.primary)
        .fullScreenCover(item: Bindable(app).assistant, onDismiss: { handleTap() }) { entry in
            AssistantView(entry: entry)
        }
        .sheet(item: Bindable(app).handoff, onDismiss: { handleTap() }) { offer in HandoffSheet(offer: offer) }
        .onChange(of: app.returnHome) { home.path = []; tab = .home }
        .onChange(of: ReminderInbox.shared.pending?.id) { handleTap() }
        .onChange(of: ReminderInbox.shared.protectedStacks) { handleTap() }
        .onChange(of: home.protectsDraft) { handleTap() }
        .onChange(of: app.plus.presented) { handleTap() }
        .onChange(of: ReminderInbox.shared.editing) { handleTap() }
        .onChange(of: mainVisible, initial: true) {
            guard mainVisible else { return }
            handleTap()
            #if DEBUG
            if let screen = DemoScreen.current, screen != "home" { home.path = MainFlow.initialHomePath }
            if let screen = DemoScreen.current, AssistantPilot.enabled {
                if screen == "assistant" { app.assistant = AssistantPresentation(source: .home) }
                if screen.hasPrefix("assistant-product:") {
                    app.assistant = AssistantPresentation(source: .product, productId: String(screen.dropFirst("assistant-product:".count)))
                }
            }
            #endif
            app.reminders.askPermissionOnce()
            app.reminders.refresh()

        }
    }
}

/// Стек одной вкладки: свой `Navigator` в окружении, все маршруты `Route`.
struct TabStack<Root: View>: View {
    @State private var nav: Navigator
    private let onRecipeLogged: (() -> Void)?
    @ViewBuilder let root: () -> Root

    init(initialPath: [Route] = [], onRecipeLogged: (() -> Void)? = nil, @ViewBuilder root: @escaping () -> Root) {
        let nav = Navigator()
        nav.path = initialPath
        _nav = State(initialValue: nav)
        self.root = root
        self.onRecipeLogged = onRecipeLogged
    }

    var body: some View {
        NavigationStack(path: $nav.path) { root().withAssistant().routes(onRecipeLogged: onRecipeLogged) }
            .environment(nav)
            .onChange(of: nav.protectsDraft, initial: true) {
                if nav.protectsDraft { ReminderInbox.shared.protectedStacks.insert(nav.id) }
                else { ReminderInbox.shared.protectedStacks.remove(nav.id) }
            }
    }
}

extension View {
    /// Все экраны, которые открываются в стеке вкладки (таб-бар остаётся; нижняя кнопка — над ним).
    func routes(onRecipeLogged: (() -> Void)? = nil) -> some View {
        navigationDestination(for: Route.self) { route in destination(route, onRecipeLogged: onRecipeLogged) }
    }

    @ViewBuilder
    private func destination(_ route: Route, onRecipeLogged: (() -> Void)?) -> some View {
            switch route {
            case .product(let id): ProductView(productId: id)
            case .recipe(let id): RecipeDetailView(id: id)
            case .recipeMeal(let recipeId, let childId, let entryId):
                RecipeMealView(recipeId: recipeId, childId: childId, entryId: entryId, onNewMealSaved: onRecipeLogged)
            case .entry(let entryId, let productId, let source): EntryView(entryId: entryId, productId: productId, source: source)
            case .customProduct(let query): CustomProductView(initialName: query)
            case .editCustomProduct(let id): CustomProductView(editId: id)
            case .child(let id): ChildEditView(childId: id)
            case .settings: SettingsView()
            case .devices: DevicesView()
            case .stats: StatsView()
            case .category(let id): CategoryProducts(id: id)
            case .preparation: PreparationView()
            case .readiness: ReadinessView()
            case .guides: GuidesView()
            case .article(let id): GuideDestination(id: id)
            case .assistantTrial(let trial): EntryView(entryId: nil, productId: trial.product, source: "assistant", trial: trial)
            case .linkEmail: LinkEmailFlow()
            case .authCode(let m): AuthCodeView(model: m)
            }
    }
}

private struct CategoryProducts: View {
    @Environment(Navigator.self) private var nav
    @State private var state = CatalogViewState()
    let id: String
    var body: some View {
        CatalogView(state: state, onPick: { nav.open(.product($0)) })
            .onAppear { state.categoryID = id }
    }
}

private struct ProductsTab: View {
    @Environment(Navigator.self) private var nav
    let state: CatalogViewState
    var body: some View {
        CatalogView(state: state, onPick: { nav.open(.product($0)) })
    }
}

extension MainFlow {
    /// Только debug: экран для скриншотов магазина (`-demo_screen`), иначе — Главная.
    fileprivate static var initialTab: Tab {
        #if DEBUG
        switch DemoScreen.current {
        case "diary", "empty-diary": return .diary
        case "profile": return .profile
        case let s? where s == "recipes" || s.hasPrefix("recipe:"): return .recipes
        case "catalog", "catalog-statuses", "entry", "compare-entry": return .products
        case let s? where s.hasPrefix("product:") || s.hasPrefix("assistant-product:"): return .products
        default: return .home
        }
        #else
        return .home
        #endif
    }

    fileprivate static var initialHomePath: [Route] {
        #if DEBUG
        // Скриншоты и проверка экрана статистики без касаний: `-demo_screen stats`.
        if DemoScreen.current == "preparation" { return [.preparation] }
        if DemoScreen.current == "readiness" { return [.readiness] }
        if DemoScreen.current == "choking" { return [.article("choking")] }
        if DemoScreen.current == "guides" { return [.guides] }
        if DemoScreen.current == "stats" { return [.stats] }
        if DemoScreen.current == "assistant-settings" { return [.settings] }
        #endif
        return []
    }

    fileprivate static var initialProductsPath: [Route] {
        #if DEBUG
        switch DemoScreen.current {
        case let s? where s.hasPrefix("product:"): return [.product(String(s.dropFirst("product:".count)))]
        case "entry", "compare-entry": return [.product("broccoli"), .entry(entryId: nil, productId: "broccoli")]
        case let s? where s.hasPrefix("assistant-product:"):
            let id = String(s.dropFirst("assistant-product:".count))
            return [.product(id)]
        default: return []
        }
        #else
        return []
        #endif
    }

    fileprivate static var initialRecipesPath: [Route] {
        #if DEBUG
        if let screen = DemoScreen.current, screen.hasPrefix("recipe:") {
            return [.recipe(String(screen.dropFirst("recipe:".count)))]
        }
        #endif
        return []
    }
}
