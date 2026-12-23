import SwiftUI
import Observation
import FirstSpoonCore

/// Черновик пробы: новая (`entryId` = nil) или редактирование существующей.
@MainActor @Observable
final class EntryViewModel {
    let owner: Child?
    var entryId: String?
    var date = LocalDate.today()
    var time = LocalDateTime.now().time
    var productId: String?
    var meal: Meal?
    var amount: Amount?
    var reaction: Reaction?
    var symptoms: Set<Symptom> = []
    var note = ""
    var saving = false
    var completed = false
    var source: String { isEditing ? "edit" : initialSource }
    private let initialSource: String
    /// Фото пробы (черновик: в пробу попадают только при «Сохранить»).
    let photos: EntryPhotosDraft

    @ObservationIgnored private let diary: DiaryRepository

    init(diary: DiaryRepository, entryId: String?, productId: String?, source: String) {
        initialSource = source
        self.diary = diary
        self.productId = productId
        let existing = entryId.flatMap { id in diary.entries.first { $0.id == id } }
        owner = entryId == nil || existing != nil ? diary.activeChild : nil
        if let e = existing {
            self.entryId = e.id; date = e.date; time = e.time ?? LocalTime(12, 0); self.productId = e.productId
            meal = e.meal; amount = e.amount; reaction = e.reaction == .unknown ? nil : e.reaction
            symptoms = Set(e.symptoms); note = e.note ?? ""
        }
        photos = EntryPhotosDraft(store: diary.photos, original: existing?.photos ?? [])
    }

    var ownsDraft: Bool {
        guard let owner, owner.id == diary.activeChild?.id else { return false }
        return entryId.map { id in diary.entries.contains { $0.id == id } } ?? true
    }

    var isEditing: Bool { entryId != nil }

    /// Повторный тап по выбранному варианту снимает выбор.
    func toggleMeal(_ m: Meal) { meal = meal == m ? nil : m }
    func toggleReaction(_ r: Reaction) { reaction = reaction == r ? nil : r }
    func toggleSymptom(_ s: Symptom) { if symptoms.contains(s) { symptoms.remove(s) } else { symptoms.insert(s) } }

    /// true — сохранено, экран закрывается.
    func save(trial: AssistantTrial? = nil) -> Bool {
        guard ownsDraft, let productId, !completed, !saving, !photos.processing else { return false }
        saving = true
        let r: Reaction = amount == .refused ? .unknown : reaction ?? .unknown
        // Симптомы имеют смысл только при «Сомнительно»/«Плохо»: при смене реакции не храним старые.
        let s = Labels.asksSymptoms(r) ? Symptom.allCases.filter(symptoms.contains) : []
        let files = photos.photos
        do {
            if let entryId {
                try diary.updateEntry(DiaryEntry(id: entryId, productId: productId, date: date, time: time, meal: meal,
                                                 amount: amount, reaction: r, symptoms: s, note: note, photos: files))
            } else {
                try diary.addEntry(productId: productId, date: date, time: time, meal: meal, amount: amount,
                                   reaction: r, symptoms: s, note: note, photos: files, source: source, trial: trial)
            }
            // По событию на каждое новое фото — только сохранённые (брошенные черновики не считаются).
            for _ in 0..<photos.commit() { Analytics.track(.entryPhotoAdded) }
            completed = true
            return true
        } catch {
            Analytics.track(.entrySaveFailed(source: source))
            saving = false
            return false
        }
    }

    func delete() -> Bool {
        guard ownsDraft, let entryId else { return false }
        do {
            try diary.deleteEntry(entryId)
            completed = true
            photos.discard()
            return true
        } catch { return false }
    }
}

/// Форма пробы: новая или редактирование существующей (тот же экран).
struct EntryView: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    let entryId: String?
    let productId: String?
    let source: String
    var trial: AssistantTrial?
    @State private var failure: String?
    @State private var stale = false
    @State private var model: EntryViewModel?
    @State private var pickProduct = false
    @State private var pickDate = false
    @State private var confirmDelete = false

    var body: some View {
        ZStack {
            if let model {
                if model.ownsDraft {
                    form(model)
                } else {
                    VStack(spacing: 16) {
                        if let owner = model.owner, app.diary.children.contains(where: { $0.id == owner.id }),
                           owner.id != app.diary.activeChild?.id {
                            Text(L.s("storage_wrong_child")).appText(.titleMedium)
                            AppButton(L.s("storage_return_child", owner.name)) { app.diary.selectChild(owner.id) }
                        } else {
                            Text(L.s("storage_owner_missing")).appText(.bodyLarge)
                            AppButton(L.s("back")) { nav.back() }
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(screenPadding)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .bottomAction {
            if let model, model.ownsDraft {
                AppButton(L.s(model.isEditing ? "entry_save_changes" : "entry_save"),
                          enabled: model.productId.flatMap { app.catalog.catalog.productsById[$0] } != nil && !model.photos.processing, loading: model.saving || model.photos.processing) {
                    if let trial, !trial.matches(app) || model.productId != trial.product || model.date != trial.day {
                        Analytics.track(.entrySaveFailed(source: source))
                        stale = true
                        return
                    }
                    if model.save(trial: trial) {
                        nav.back()
                        if trial == nil && !model.isEditing { app.offerHandoff(after: model) }
                    } else { failure = "storage_save_error" }
                }
                .padding(.horizontal, screenPadding)
                .padding(.vertical, 12)
            }
        }
        .appScreen()
        .navigationTitle(L.s(entryId != nil ? "entry_edit_title" : "entry_title"))
        .toolbar {
            if model?.isEditing == true && model?.ownsDraft == true {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Image("ic_trash").resizable().scaledToFit().frame(width: 24, height: 24).foregroundStyle(AppColors.alert)
                    }.accessibilityLabel(L.s("entry_delete"))
                }
            }
        }
        .onAppear {
            ReminderInbox.shared.editing = true
            guard model == nil else { return }
            let m = EntryViewModel(diary: app.diary, entryId: entryId, productId: productId, source: source)
            #if DEBUG
            // Скриншоты (`-demo_screen entry`): дневное время и «Обед», как в Android, а не текущее время.
            if DemoScreen.current == "entry" && entryId == nil { m.time = LocalTime(12, 30); m.meal = .lunch }
            #endif
            Analytics.track(.entryFormOpened(source: m.source))
            if productId == nil && entryId == nil && (source == "diary" || source == "reminder") {
                pickProduct = true
            }
            model = m
        }
        // Вкладка может исчезнуть временно. Незавершённый импорт и фото принадлежат черновику.
        .onDisappear {
            ReminderInbox.shared.editing = false
            if let model, !model.completed { Analytics.track(.entryFormAbandoned(source: model.source)) }
        }
        .sheet(isPresented: $pickProduct) {
            ProductPicker { id in model?.productId = id; pickProduct = false } onClose: { pickProduct = false }
        }
        .sheet(isPresented: $pickDate) {
            if let model { DateTimeSheet(date: Bindable(model).date, time: Bindable(model).time) { pickDate = false } }
        }
        .alert(L.s("assistant_trial_stale"), isPresented: $stale) {
            Button(L.s("back")) { nav.back() }
        }
        .alert(L.s("entry_delete_confirm"), isPresented: $confirmDelete) {
            Button(L.s("delete"), role: .destructive) {
                if model?.delete() == true { nav.back() } else { failure = "storage_delete_error" }
            }
            Button(L.s("cancel"), role: .cancel) {}
        }
        .alert(failure.map { L.s($0) } ?? "", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button(L.s("ok"), role: .cancel) {}
        }
    }

    private func form(_ model: EntryViewModel) -> some View {
        @Bindable var model = model
        let product = model.productId.flatMap { app.catalog.catalog.productsById[$0] }
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if app.diary.children.count > 1, let owner = model.owner {
                    Text(owner.name).appText(.titleMedium).foregroundStyle(AppColors.ink)
                }
                section("entry_product") {
                    if let product {
                        ProductCard(productId: product.id, name: product.name,
                                    onTap: trial == nil ? { pickProduct = true } : nil,
                                    supporting: { EmptyView() }, trailing: { if trial == nil { Chevron() } },
                                    footer: { EmptyView() })
                    } else {
                        ActionRow(title: L.s("entry_product_pick"), titleColor: AppColors.inkMuted) { pickProduct = true }
                    }
                }
                section("entry_datetime") {
                    ActionRow(title: "\(dayText(model.date)), \(UiLocale.time(model.time))", icon: "ic_tab_diary") { pickDate = true }
                }
                section("entry_meal") {
                    TileGrid(items: Meal.allCases) { m in
                        ChoiceTile(label: Labels.label(m), selected: model.meal == m, illustration: Labels.illustration(m), minHeight: 56) { model.toggleMeal(m) }
                    }
                }
                section(app.diary.activeChild?.sex == .female ? "entry_amount_girl" : "entry_amount") {
                    TileGrid(items: Amount.currentChoices(including: model.amount)) { value in
                            ChoiceTile(label: value == .refused ? L.s(app.diary.activeChild?.sex == .female ? "amount_refused_girl" : "amount_refused_boy") : Labels.label(value), selected: model.amount == value, minHeight: 56) {
                                model.amount = model.amount == value ? nil : value
                            }
                    }
                }
                if model.amount != .refused { section(app.diary.activeChild?.sex == .female ? "entry_reaction_girl" : "entry_reaction") {
                    if model.reaction == Reaction.none { Text(Labels.label(Reaction.none)).appText(.bodyMedium) }
                    ReactionChoices { r in
                        ChoiceTile(label: Labels.label(r), selected: model.reaction == r, illustration: Labels.illustration(r)) { model.toggleReaction(r) }
                    }
                }
                }
                if model.amount != .refused && Labels.asksSymptoms(model.reaction) {
                    section("entry_symptoms") {
                        FlowLayout(spacing: 8) {
                            ForEach(Symptom.allCases, id: \.self) { s in
                                AppChip(label: Labels.label(s), selected: model.symptoms.contains(s)) { model.toggleSymptom(s) }
                            }
                        }
                        Text(L.s("entry_photos_reaction_hint")).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted)
                            .padding(.leading, 6)
                    }
                }
                section(L.s("entry_note") + " " + L.s("entry_optional"), raw: true) {
                    AppTextField(text: Binding(get: { model.note }, set: { model.note = String($0.prefix(500)) }),
                                 placeholder: L.s("entry_note_hint"), multiline: true)
                }
                section(L.s("entry_photos") + " " + L.s("entry_optional"), raw: true) {
                    EntryPhotosSection(draft: model.photos)
                }

            }
            .padding(.horizontal, screenPadding)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// `raw` — заголовок уже готовым текстом, иначе это ключ строки.
    private func section<C: View>(_ title: String, raw: Bool = false, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(raw ? title : L.s(title))
            content()
        }
        .padding(.top, 8)
    }

    private func dayText(_ d: LocalDate) -> String {
        let today = LocalDate.today()
        if d == today { return L.s("entry_today") }
        if d == today.minusDays(1) { return L.s("entry_yesterday") }
        return UiLocale.dayMonthShort(d)
    }
}

/// Сетка 2 колонки из плиток выбора.
struct TileGrid<T: Hashable, Tile: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let items: [T]
    @ViewBuilder let tile: (T) -> Tile
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize >= .xxLarge ? 1 : 2), spacing: 12) {
            ForEach(items, id: \.self) { tile($0) }
        }
    }
}

/// Дата и время пробы. Будущее недоступно.
struct DateTimeSheet: View {
    @Binding var date: LocalDate
    @Binding var time: LocalTime
    let onDone: () -> Void

    @State private var draft: Date?
    @ScaledMetric(relativeTo: .title3) private var headerHeight: CGFloat = 24

    var body: some View {
        let initial = Calendar.current.date(from: DateComponents(
            year: date.year, month: date.month, day: date.day, hour: time.hour, minute: time.minute)) ?? Date()
        let selection = Binding(get: { draft ?? initial }, set: { draft = $0 })
        VStack(spacing: 10) {
            Text(L.s("entry_datetime")).appText(.titleLarge)
                .multilineTextAlignment(.center)
            DatePicker(L.s("entry_datetime"), selection: selection, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.locale, UiLocale.locale)
            AppButton(L.s("onb_done")) {
                let picked = min(selection.wrappedValue, Date())
                date = .today(picked)
                let c = Calendar.current.dateComponents([.hour, .minute], from: picked)
                time = LocalTime(c.hour ?? 12, c.minute ?? 0)
                onDone()
            }
            .padding(.horizontal, screenPadding)
        }
        .presentationDetents([.height(338 + headerHeight)])
        .presentationDragIndicator(.visible)
        .presentationBackground(AppColors.surface)
    }
}

/// Выбор продукта для пробы: каталог в режиме выбора; «+» создаёт свой продукт и сразу выбирает его.
struct ProductPicker: View {
    let onPick: (String) -> Void
    let onClose: () -> Void
    @State private var nav = Navigator()
    @State private var state = CatalogViewState()

    var body: some View {
        NavigationStack(path: $nav.path) {
            CatalogView(state: state, pickMode: true, onBack: onClose, onPick: onPick)
                .navigationDestination(for: Route.self) { route in
                    if case .customProduct(let query) = route { CustomProductView(initialName: query, onCreated: onPick) }
                }
        }
        .environment(nav)
    }
}
