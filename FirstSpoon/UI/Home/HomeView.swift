import SwiftUI
import FirstSpoonCore

/// Проба сегодня. `status`/`tries` — состояние продукта сейчас (бейдж); `nextTry` — «Завтра — N-я проба»,
/// только для активной серии без реакции (одна серия за раз — обещать можно только её).
struct TodayItem: Identifiable {
    let id: String
    let productId: String
    let name: String
    let reaction: Reaction
    var refused = false
    var time: LocalTime?
    var status: ProductStatus?
    var showTrialNumber = false
    var tries = 0
    var nextTry: Int?
}
struct ProgressItem: Identifiable { var id: String { productId }; let productId: String; let name: String; let tries: Int; let status: ProductStatus }

/// Состояние главной — чистая функция данных дневника, каталога и рекомендации (порт Android `HomeViewModel`).
/// Один продукт — одна карточка (Android `docs/product-rules.md` «Главный экран»): дали сегодня → только в «Сегодня»;
/// предложен в рекомендации → только там. Одна серия за раз: активная — «Знакомимся сейчас» (если её не видно выше),
/// остальные начатые — «Ждут очереди»; во время паузы ждут все.
struct HomeState {
    var introduced: Set<String> = []
    var today: [TodayItem] = []
    var todayRecords: [DiaryTimelineItem] = []
    var inProgress: [ProgressItem] = []
    var attention: [ProgressItem] = []
    /// Начатые, но не активные продукты — ждут очереди, без кнопки записи (одна серия за раз).
    var queued: [ProgressItem] = []
    var recommendation: Recommendation?
    var notReady: Bool { if case .notReady = recommendation { return true } else { return false } }
    var isEmpty: Bool { todayRecords.isEmpty && inProgress.isEmpty && attention.isEmpty && introduced.isEmpty }

    /// Продукт для формы «Записать пробу»: из рекомендации (новый или продолжить серию), иначе пустая форма.
    var entryProductId: String? {
        switch recommendation {
        case .tryNew(let id, _), .continueSeries(let id, _, _): return id
        default: return nil
        }
    }

    /// Пауза после реакции — до какого дня (для подписи в «Ждут очереди»).
    var pauseUntil: LocalDate? { if case .wait(let until, _, _) = recommendation { return until } else { return nil } }

    @MainActor init(diary: DiaryRepository, catalog: Catalog, result: RecommendationResult?, date: LocalDate = .today()) {
        func name(_ id: String) -> String { catalog.productsById[id]?.name ?? id }
        // Порядок как у Android (LinkedHashMap): по первому появлению в пробах (свежие сверху), затем отметки.
        let map = diary.progressByProduct
        var order: [String] = []
        var seen = Set<String>()
        for id in diary.entries.map(\.productId) + diary.marks.keys.sorted() where seen.insert(id).inserted { order.append(id) }
        let progress = order.compactMap { map[$0] }
        func item(_ p: ProductProgress) -> ProgressItem { ProgressItem(productId: p.productId, name: name(p.productId), tries: p.tries, status: p.status) }
        introduced = Set(progress.compactMap { $0.status == .introduced ? $0.productId : nil })
        let started = progress.filter { $0.status == .inProgress }.map(item)

        let r = result?.recommendation
        recommendation = r
        let todayEntries = diary.entries.filter { $0.date == date }
        todayRecords = DiaryTimelineItem.newestFirst(entries: todayEntries, meals: diary.recipeMeals.filter { $0.date == date })
        let todayIds = Set(todayEntries.map(\.productId))
        let shownInCard = r?.productId
        let active = result?.activeSeries
        let paused = pauseUntil != nil
        attention = progress.filter { $0.status.needsAttention && !todayIds.contains($0.productId) }.map(item)
        today = todayEntries.map { e in
            let p = map[e.productId]
            var t = TodayItem(id: e.id, productId: e.productId, name: name(e.productId), reaction: e.reaction,
                              refused: !e.isTrial, time: e.time, status: p?.status, tries: p?.tries ?? 0)
            t.showTrialNumber = t.status == .inProgress ||
                (t.status == .reaction && t.tries < FeedingRules.seriesTarget && diary.marks[e.productId] != .known)
            if e.isTrial && e.productId == active && t.status == .inProgress && t.reaction != .reaction && t.reaction != .unsure && !paused {
                t.nextTry = t.tries + 1
            }
            return t
        }
        let activeItem = active.flatMap { id in !todayIds.contains(id) && id != shownInCard ? started.first { $0.productId == id } : nil }
        let queuedItems = (result?.queued ?? []).filter { !todayIds.contains($0) && $0 != shownInCard }
            .compactMap { id in started.first { $0.productId == id } }
        if let activeItem, !paused { inProgress = [activeItem] }
        queued = (paused ? [activeItem].compactMap { $0 } : []) + queuedItems
    }
}

struct HomeView: View {
    @Environment(\.mainVisible) private var mainVisible
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav

    var body: some View {
        let result = app.recommendations.result
        let state = HomeState(diary: app.diary, catalog: app.catalog.catalog, result: result)
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                let tried = app.diary.triedCount
                if !state.notReady, let rec = state.recommendation {
                    RecommendationCard(rec: rec, catalog: app.catalog.catalog,
                        onOpenProduct: { Analytics.track(.recommendationOpened); nav.open(.product($0)) },
                        onOther: { app.recommendations.skip($0) })
                        .onChange(of: mainVisible, initial: true) {
                            if mainVisible, state.entryProductId != nil { Analytics.track(.recommendationShown) }
                        }
                }
                if let child = app.diary.activeChild,
                   state.notReady || ((1...2).contains(tried) && child.profile.feedingReadiness != "ready") {
                    ReadinessOverview(child: child, count: tried) {
                        Analytics.track(.readinessOpened(source: "home"))
                        nav.open(.readiness)
                    }
                }
                if tried == 0 {
                    SectionTitle(L.s("rc_prepare"))
                    AppCard(onTap: { nav.open(.preparation) }) {
                        HStack(spacing: 14) {
                            SharedArt(name: "readiness_highchair").frame(width: 56, height: 56)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L.s("rc_how")).appText(.titleMedium)
                                Text(L.s("rc_how_hint")).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted)
                            }
                            Spacer()
                            Chevron()
                        }
                    }.onChange(of: mainVisible, initial: true) {
                        if mainVisible { Analytics.track(.readinessAction(action: "preparation_shown")) }
                    }
                }
                SectionTitle(L.s("home_today"))
                    ForEach(state.todayRecords) { record in
                        switch record {
                        case .product(let entry):
                            if let item = state.today.first(where: { $0.id == entry.id }) {
                                TodayCard(item: item) { nav.open(.entry(entryId: item.id, productId: nil)) }
                            }
                        case .meal(let meal):
                            RecipeMealCard(meal: meal) {
                                nav.open(.recipeMeal(recipeId: nil, childId: nil, entryId: meal.id))
                            }
                        }
                    }

                AppButton(L.s("home_new_entry"), icon: "ic_add_square_fill") {
                    let pid = state.entryProductId
                    if pid != nil { Analytics.track(.recommendationRecord) }
                    nav.open(.entry(entryId: nil, productId: pid, source: pid == nil ? "home" : "recommendation"))
                }
                SectionTitle(L.s("stats_title")).id("progress")
                DashboardProgress(known: state.introduced, active: result?.activeSeries)
                if !state.attention.isEmpty {
                    SectionTitle(L.s("home_attention"))
                    ForEach(state.attention) { item in
                        progressCard(item)
                    }
                }
                if !state.inProgress.isEmpty {
                    SectionTitle(L.s("home_in_progress"))
                    // Активная серия, которую не видно выше. Записывают общей кнопкой внизу.
                    ForEach(state.inProgress) { item in
                        progressCard(item)
                    }
                }
                if !state.queued.isEmpty {
                    SectionTitle(L.s("home_queue"))
                    let note = state.pauseUntil.map { L.s("home_queue_pause", UiLocale.dayMonth($0).replacingOccurrences(of: " ", with: "\u{00A0}")) }
                        ?? L.s("home_queue_after")
                    ForEach(state.queued) { item in
                        progressCard(item, note: note)
                    }
                }
                GuideStrip().id("guides")
            }
            .padding(.horizontal, screenPadding)
            .padding(.bottom, 24)
        }
        #if DEBUG
        .task {
            // Скриншоты: `-demo_screen home_progress` — главная, прокрученная к прогрессу и «Требуют внимания».
            if DemoScreen.current == "home_guides" {
                try? await Task.sleep(for: .milliseconds(500))
                proxy.scrollTo("guides", anchor: .bottom)
            } else if DemoScreen.current == "home_progress" {
                try? await Task.sleep(for: .milliseconds(400))
                proxy.scrollTo("progress", anchor: .top)
            }
        }
        #endif
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if app.plus.visible && !app.plus.entitled {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { app.plus.show("home") } label: {
                        HStack(spacing: 4) {
                            Image("ic_sparkles").resizable().scaledToFit().frame(width: 20, height: 20)
                            Text(L.s("plus_short")).appText(.labelMedium)
                        }.fixedSize()
                    }
                }
            }
            ToolbarItem(placement: .topBarLeading) { ChildMenu(onAdd: { nav.open(.child(nil)) }) }
        }
    }
    private func progressCard(_ item: ProgressItem, note: String? = nil) -> some View {
        let trailingStatus = (item.status == .allergy || item.status == .excluded) && typeSize <= .large
        return ProductCard(productId: item.productId, name: item.name, onTap: { nav.open(.product(item.productId)) }) {
            if !trailingStatus {
                StatusBadge(status: item.status, tries: item.tries)
            }
        } trailing: {
            if trailingStatus {
                StatusBadge(status: item.status, tries: item.tries).fixedSize()
            }
            Chevron()
        } footer: {
            if let note { Text(note).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted) }
        }
    }
}

/// Проба сегодня: время, бейдж, «Как прошло?», реакция; «Завтра — N-я проба» для активной серии.
private struct TodayCard: View {
    @Environment(AppContainer.self) private var app
    let item: TodayItem
    let onTap: () -> Void
    var body: some View {
        ProductCard(productId: item.productId, name: item.name, onTap: onTap,
                    supporting: {
                        VStack(alignment: .leading, spacing: 4) {
                            if item.status == .allergy || item.status == .excluded {
                                StatusBadge(status: item.status ?? .excluded, tries: item.tries)
                            }
                            let status = item.status == .introduced ? L.s("status_introduced") :
                                item.showTrialNumber ? L.s("home_today_series", item.tries, FeedingRules.seriesTarget) : nil
                            HStack(spacing: 6) {
                                Text([item.time.map(UiLocale.time), status].compactMap { $0 }.joined(separator: " · "))
                                    .appText(.bodyMedium).foregroundStyle(AppColors.inkMuted)
                                if item.status == .reaction && item.reaction != .reaction && item.reaction != .unsure {
                                    Image("ic_warning_fill").resizable().frame(width: 16, height: 16)
                                        .foregroundStyle(AppColors.alert).accessibilityLabel(L.s("status_reaction"))
                                }
                            }
                        }
                    },
                    trailing: {
                        if !item.refused && item.reaction != .unknown { ReactionArt(value: item.reaction) }
                        Chevron()
                    },
                    verticalInset: 12, footer: {
                        VStack(alignment: .leading, spacing: 10) {
                            if item.refused { Text(L.s("amount_refused")).appText(.bodyMedium) } else {
                            HStack(spacing: 10) {
                                chip(.good, "reaction_none")
                                chip(.reaction, "reaction_yes")
                            }
                        }
                    }})
    }

    /// Повторный тап снимает отметку — снова «наблюдаем».
    private func chip(_ value: Reaction, _ label: String) -> some View {
        AppChip(label: L.s(label), selected: item.reaction == value, expand: true) {
            if (try? app.diary.setReaction(item.id, item.reaction == value ? .unknown : value)) != true {
                onTap()
            }
        }
    }
}

/// Выбор активного ребёнка — системное меню в навбаре: аватар активного, список детей, «Добавить ребёнка».
struct ChildMenu: View {
    @Environment(AppContainer.self) private var app
    let onAdd: () -> Void
    var body: some View {
        Menu {
            ForEach(app.diary.children) { child in
                let selected = app.diary.activeChild?.id == child.id
                Button { app.diary.selectChild(child.id) } label: {
                    Label("\(child.name) · \(Labels.ageText(child))",
                          systemImage: selected ? "checkmark" : "person")
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Divider()
            Button(action: onAdd) { Label(L.s("child_add"), image: "ic_plus") }
        } label: {
            if let child = app.diary.activeChild {
                HStack(spacing: 6) {
                    ChildAvatar(child: child, size: 32)
                    Text(child.name).appText(.titleLarge).lineLimit(1).truncationMode(.tail)
                    Image(systemName: "chevron.down").font(.caption)
                }.foregroundStyle(AppColors.ink)
            }
        }
        .accessibilityLabel(L.s("child_switch"))
    }
}
