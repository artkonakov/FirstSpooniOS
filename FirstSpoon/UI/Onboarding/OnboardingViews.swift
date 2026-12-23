import SwiftUI
import Observation
import FirstSpoonCore

/// Шаги онбординга: основные поля ребёнка, «что уже ест», вопросы профиля из реестра `ProfileQuestion`.
/// Новый вопрос в реестре сам становится шагом. Порт Android `OnboardingStep`.
enum OnboardingStep: Hashable {
    case goals, solids, name, sex, birthDate
    /// «Какие продукты малыш уже ест?» — основные продукты, сохраняются отметкой «Уже введён».
    case knownFoods
    case question(ProfileQuestion)
    /// Все возможные шаги.
    static let all: [OnboardingStep] =
        [.goals, .solids, .name, .sex, .birthDate, .knownFoods] + ProfileQuestion.allCases.filter(\.inOnboarding).map { .question($0) }

    /// Шаги для текущих ответов (развилка, Android docs/product-rules.md «Онбординг»): если малыш уже что-то ест,
    /// вопросы о навыках и интересе к еде не задаём.
    static func forAnswers(alreadyEating: Bool) -> [OnboardingStep] {
        all.filter { step in
            if case .question(let q) = step, q.onlyBeforeStart, alreadyEating { return false }
            return true
        }
    }

    /// Ключ шага — тот же, что в Android (маршрут и параметр `step` события `onboarding_step`).
    var key: String {
        switch self {
        case .goals: return "feeding_goals"
        case .solids: return "solids_started"
        case .name: return "name"
        case .sex: return "sex"
        case .birthDate: return "birth"
        case .knownFoods: return "known_foods"
        case .question(let q): return "q_" + q.key
        }
    }

    /// Шаги, которые можно пропустить без ответа.
    var skippable: Bool {
        switch self {
        case .sex, .knownFoods: return true
        case .question(let q): return q.kind == .single
        default: return false
        }
    }

    var texts: (String, String) {
        switch self {
        case .goals: return (L.s("onb_goals_title"), L.s("onb_goals_subtitle"))
        case .solids: return (L.s("onb_solids_title"), "")
        case .name: return (L.s("onb_name_title"), "")
        case .sex: return (L.s("onb_sex_title"), "")
        case .birthDate: return (L.s("onb_birth_title"), L.s("onb_birth_subtitle"))
        case .knownFoods: return ("", L.s("onb_known_subtitle"))
        case .question(let q): return (Labels.title(q), Labels.subtitle(q))
        }
    }
}

/// Общий VM всех шагов. Если ребёнок уже есть (повторный онбординг) — ответы предзаполняются и сохраняются в него.
@MainActor @Observable
final class OnboardingViewModel {
    static let goals = ["getting_started", "choking", "allergens", "nutrition", "meal_planning", "browsing"]
    static let goalKeys = ["start", "choking", "allergens", "nutrition", "meals", "browse"]
    var selectedGoals: Set<String> = []
    var solids: Bool?
    var childId: String?
    var resume = 0
    private let tokens: TokenStore
    private struct Draft: Codable, Equatable {
        var owner: String?
        var step: String?
        var index: Int
        var name: String
        var sex: Sex?
        var day: Int?
        var answers: [String:String]
        var known: Set<String>
    }
    private var updatedProfile: ChildProfile {
        var data = profile.answers
        data["feeding_goals"] = selectedGoals.sorted().joined(separator: ",")
        data["solids_started"] = solids.map(String.init)
        return ChildProfile(data)
    }
    func saveDraft(_ step: OnboardingStep) {
        guard childId == nil, !saving, let index = steps.firstIndex(of: step) else { return }
        let draft = Draft(owner: tokens.userId ?? "local", step: step.key, index: index, name: name, sex: sex, day: birthDate?.epochDay,
                          answers: updatedProfile.answers, known: knownFoods)
        if let data = try? JSONEncoder().encode(draft) { tokens.questionnaire = data.base64EncodedString() }
    }
    var name = ""
    var sex: Sex?
    var birthDate: LocalDate?
    var profile = ChildProfile()
    /// Отмеченные основные продукты (`FeedingReadiness.knownFoodsChoices`).
    var knownFoods: Set<String> = []
    /// Что было отмечено «Уже введён» до онбординга (повторный онбординг) — чтобы снять снятые.
    private(set) var knownBefore: Set<String> = []
    /// Продукты, которые уже есть в дневнике (пробы): отмечены сами, отметку «Уже введён» им не ставим и снять нельзя.
    private(set) var inDiary: Set<String> = []
    /// История, которая сохраняется при снятии всех видимых отметок.
    private var hasOtherFoodHistory = false
    var saveFailed = false
    var saving = false

    @ObservationIgnored private let diary: DiaryRepository
    @ObservationIgnored private let store: OnboardingStore
    let allergens: [Allergen]
    /// Основные продукты для шага «уже ест»: id → название.
    let knownFoodChoices: [(String, String)]

    init(diary: DiaryRepository, catalog: CatalogRepository, store: OnboardingStore, tokens: TokenStore) {
        self.tokens = tokens
        self.diary = diary
        self.store = store
        allergens = catalog.base.allergens
        let products = catalog.base.productsById
        let blocked = Set(diary.marks.filter { $0.value == .allergy || $0.value == .excluded }.keys)
        knownFoodChoices = FeedingReadiness.knownFoodsChoices.filter { !blocked.contains($0) }
            .compactMap { id in products[id].map { (id, $0.name) } }
        let child = diary.activeChild
        if let child {
            childId = child.id; name = child.name; sex = child.sex; birthDate = child.birthDate; profile = child.profile
            let choices = Set(FeedingReadiness.knownFoodsChoices)
            let allKnown = Set(diary.marks.filter { $0.value == .known }.keys)
            let before = allKnown.intersection(choices)
            let fromDiary = Set(diary.entries.filter(\.isTrial).map(\.productId)).intersection(choices)
            knownBefore = before
            inDiary = fromDiary
            hasOtherFoodHistory = diary.entries.contains(where: \.isTrial) || !allKnown.isSubset(of: choices)
            knownFoods = before.union(fromDiary.subtracting(blocked))
        }
        if child == nil, let raw = tokens.questionnaire, let data = Data(base64Encoded: raw),
           let draft = try? JSONDecoder().decode(Draft.self, from: data), draft.owner == (tokens.userId ?? "local") || ((draft.owner == nil || draft.owner == "local") && tokens.email == nil) {
            name = draft.name
            sex = draft.sex
            birthDate = draft.day.map(LocalDate.init(epochDay:))
            profile = ChildProfile(draft.answers)
            knownFoods = draft.known.intersection(knownFoodChoices.map { $0.0 })
            resume = draft.step.flatMap { key in OnboardingStep.all.firstIndex { $0.key == key } } ?? min(max(draft.index, 0), OnboardingStep.all.count - 1)
        }
        selectedGoals = Set((profile.answers["feeding_goals"] ?? "").split(separator: ",").map(String.init))
        solids = profile.answers["solids_started"].flatMap(Bool.init)
        selectedGoals.formIntersection(Self.goals)
        if let invalid = steps.prefix(resume).firstIndex(where: { !canContinue($0) }) { resume = invalid }

    }

    /// Для развилки: уже ест — по отметкам в шаге или по дневнику.
    var alreadyEating: Bool { !knownFoods.isEmpty || hasOtherFoodHistory }
    var steps: [OnboardingStep] { OnboardingStep.forAnswers(alreadyEating: alreadyEating) }
    func next(after step: OnboardingStep) -> OnboardingStep? {
        guard let i = steps.firstIndex(of: step), i + 1 < steps.count else { return nil }
        return steps[i + 1]
    }

    /// Обязательны имя и дата рождения (от неё зависит фильтр по возрасту), остальное можно пропустить.
    func canContinue(_ step: OnboardingStep) -> Bool {
        switch step {
        case .goals: return !selectedGoals.isEmpty
        case .solids: return solids != nil
        case .name: return !name.trimmingCharacters(in: .whitespaces).isEmpty
        case .birthDate: return birthDate.map { $0 <= LocalDate.today() } ?? false
        default: return true
        }
    }

    func hasAnswer(_ step: OnboardingStep) -> Bool {
        switch step {
        case .sex: return sex != nil
        case .knownFoods: return !knownFoods.isEmpty
        case .question(let q): return profile.isAnswered(q)
        default: return true
        }
    }

    func setSex(_ v: Sex) {
        sex = sex == v ? nil : v
        Analytics.track(.onboardingOptionChanged(option: .sex(v), selected: sex == v))
    }

    func toggleSingle(_ question: ProfileQuestion, _ code: String) {
        profile = profile.toggleSingle(question, code)
        if question == .milkFeeding, let choice = AnalyticsEvent.OnboardingOption.MilkFeeding(rawValue: code) {
            Analytics.track(.onboardingOptionChanged(option: .milkFeeding(choice), selected: profile.single(question) == code))
        }
    }

    func toggleKnownFood(_ id: String) {
        // Продукт из дневника снять нельзя — его пробы уже записаны.
        guard !inDiary.contains(id), knownFoodChoices.contains(where: { $0.0 == id }) else { return }
        if knownFoods.contains(id) { knownFoods.remove(id) } else { knownFoods.insert(id) }
    }

    /// Шаг показан — воронка онбординга.
    func onStepShown(_ step: OnboardingStep) { Analytics.track(.onboardingStep(step: step.key)) }

    /// Сохраняет ребёнка и отмечает онбординг пройденным — корневой граф покажет подготовку и Главную.
    func finish() {
        guard !saving, canContinue(.name) else { return }
        saving = true
        saveFailed = false
        do {
            let readiness: FeedingReadiness.Result? = alreadyEating ? .alreadyStarted :
                profile.feedingReadiness.flatMap(FeedingReadiness.Result.init(rawValue:))
            let base = updatedProfile
            let id = try diary.saveChild(id: childId, name: name, birthDate: birthDate, sex: sex,
                                         profile: base.feedingReadiness == nil ? base.withReadiness("pending") : base,
                                         addKnown: knownFoods.subtracting(inDiary).subtracting(knownBefore),
                                         removeKnown: knownBefore.subtracting(knownFoods))
            diary.selectChild(id)
            Analytics.track(.onboardingCompleted(readiness: readiness, knownFoods: knownFoods, inDiary: inDiary))
            if !UserDefaults.standard.bool(forKey: "ever_onboarded") { Analytics.track(.completedRegistration) }
            for goal in Self.goals where selectedGoals.contains(goal) { Analytics.track(.onboardingOptionSaved(option: .goal(goal))) }
            if let solids { Analytics.track(.onboardingOptionSaved(option: .solids(solids))) }
            if let sex { Analytics.track(.onboardingOptionSaved(option: .sex(sex))) }
            if let code = profile.single(.milkFeeding), let milk = AnalyticsEvent.OnboardingOption.MilkFeeding(rawValue: code) {
                Analytics.track(.onboardingOptionSaved(option: .milkFeeding(milk)))
            }
            tokens.questionnaire = nil
            store.saveQuestionnaire()
        } catch {
            saving = false
            saveFailed = true
        }
    }
}

struct OnboardingPreparationView: View {
    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .appScreen()
    }

    private var content: some View {
        VStack(spacing: 0) {
            SharedArt(name: "readiness_first_meal").frame(width: 124, height: 124)
            Text(L.s("onb_preparing")).appText(.headlineMedium).padding(.top, 20)
            Text(L.s("onb_profile_saved")).appText(.bodyLarge).foregroundStyle(.secondary).padding(.top, 8)
            ProgressView().controlSize(.large).padding(.top, 32)
        }
        .multilineTextAlignment(.center)
        .padding(screenPadding)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct OnboardingFlow: View {
    @Environment(AppContainer.self) private var app

    var body: some View {
        OnboardingStack(model: OnboardingViewModel(diary: app.diary, catalog: app.catalog, store: app.onboarding, tokens: app.tokens))
    }
}

/// Модель создаётся один раз (`@State` хранит первое значение), шаги — в стеке навигации.
private struct OnboardingStack: View {
    @Environment(AppContainer.self) private var app
    @State var model: OnboardingViewModel
    @State private var path: [OnboardingStep]
    @Environment(\.scenePhase) private var phase

    init(model: OnboardingViewModel) {
        _model = State(initialValue: model)
        _path = State(initialValue: Array(model.steps.dropFirst().prefix(model.resume)))
    }

    var body: some View {
        NavigationStack(path: $path) {
            OnboardingStepView(model: model, step: OnboardingStep.all[0], path: $path)
                .navigationDestination(for: OnboardingStep.self) { OnboardingStepView(model: model, step: $0, path: $path) }
        }
        .onChange(of: phase) { if phase != .active { model.saveDraft(path.last ?? .goals) } }
        .onChange(of: path, initial: true) {
            let current = path.last ?? .goals
            model.saveDraft(current)
            model.onStepShown(current)
            app.reminders.stepShown()
        }
        .alert(L.s("error_generic"), isPresented: $model.saveFailed) {
            Button(L.s("retry")) { model.finish() }
            Button(L.s("cancel"), role: .cancel) {}
        }
    }
}

/// Один шаг: прогресс, крупный вопрос, ответ, «Далее» внизу.
struct OnboardingStepView: View {
    @Bindable var model: OnboardingViewModel
    let step: OnboardingStep
    @Binding var path: [OnboardingStep]
    @Environment(AppContainer.self) private var app

    private var isLast: Bool { step == model.steps.last }
    private var isFirst: Bool { step == OnboardingStep.all[0] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                let steps = model.steps
                StepIndicator(current: max(0, steps.firstIndex(of: step) ?? 0), total: steps.count)
                QuestionHeader(title: title, hint: step.texts.1)
                content
            }
            .padding(.horizontal, screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .bottomAction {
            VStack(spacing: 14) {
                if step == .birthDate, let date = model.birthDate {
                    BirthDateFeedback(date: date, name: model.name, sex: model.sex)
                }
                AppButton(L.s(isLast ? "onb_done" : "onb_next"), enabled: model.canContinue(step), loading: model.saving, action: next)
            }
            .padding(.horizontal, screenPadding)
            .padding(.vertical, 12)
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // «Назад» с первого шага — на приветствие: только гость при первом знакомстве (`canReturnToWelcome`).
            if isFirst && app.canReturnToWelcome {
                ToolbarItem(placement: .topBarLeading) {
                    StepBackButton { app.auth.returnToWelcome() }
                }
            }
            if step.skippable && !model.hasAnswer(step) {
                ToolbarItem(placement: .primaryAction) { Button(L.s("onb_skip"), action: next) }
            }
        }
    }

    private var title: String {
        // Как в Android, если имя нельзя просклонять, берём вопрос без подстановки.
        if UiLocale.language == .ru {
            let nameCase: NameCase = step == .solids ? .dative : .genitive
            if let name = NameCases.inflect(model.name, sex: model.sex, case: nameCase) {
                switch step {
                case .birthDate: return L.s("onb_birth_title_named", name)
                case .question(.eczema): return L.s("onb_eczema_title_named", name)
                case .solids: return L.s("onb_solids_title_named", name)
                default: break
                }
            }
        }
        guard step == .knownFoods else { return step.texts.0 }
        let n = model.name.trimmingCharacters(in: .whitespaces)
        return L.s("onb_known_title", n.isEmpty ? L.s("default_child_name").lowercased(with: UiLocale.locale) : n)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .goals:
            ForEach(OnboardingViewModel.goals.indices, id: \.self) { i in
                let code = OnboardingViewModel.goals[i]
                let key = OnboardingViewModel.goalKeys[i]
                let selected = model.selectedGoals.contains(code)
                let subtitle = key == "nutrition" && !model.name.isEmpty && UiLocale.language == .ru
                    ? L.s("onb_goal_nutrition_subtitle_named",
                          childName(model.name, sex: model.sex, case: .genitive, fallback: "child_name_fallback_gen"))
                    : L.s("onb_goal_" + key + "_subtitle")
                ChoiceRow(label: L.s("onb_goal_" + key), selected: selected,
                          illustration: key == "nutrition" ? .product("broccoli") : .shared("onboarding_" + key),
                          subtitle: subtitle, multiple: true) {
                    if selected { model.selectedGoals.remove(code) } else { model.selectedGoals.insert(code) }
                    Analytics.track(.onboardingOptionChanged(option: .goal(code), selected: !selected))
                    model.saveDraft(step)
                }
            }
        case .solids:
            ForEach([true, false], id: \.self) { answer in
                ChoiceRow(label: L.s(answer ? "answer_yes" : "onb_solids_not_yet"), selected: model.solids == answer) {
                    model.solids = answer
                    Analytics.track(.onboardingOptionChanged(option: .solids(answer), selected: true))
                    model.saveDraft(step)
                }
            }
        case .name:
            AppTextField(text: Binding(get: { model.name }, set: { model.name = String($0.prefix(40)) }),
                         placeholder: L.s("child_name"), capitalization: .words,
                         onSubmit: { if model.canContinue(step) { next() } })
        case .sex:
            HStack(spacing: 12) {
                ForEach(Sex.allCases, id: \.self) { sex in
                    ChoiceTile(label: Labels.label(sex), selected: model.sex == sex,
                               portrait: sex == .male ? "onboarding_boy" : "onboarding_girl", minHeight: 150) {
                        model.setSex(sex)
                    }
                }
            }.fixedSize(horizontal: false, vertical: true)
        case .birthDate:
            BirthDatePicker(value: $model.birthDate)
        case .knownFoods:
            FlowLayout(spacing: 8) {
                ForEach(model.knownFoodChoices, id: \.0) { id, label in
                    MultiChoiceChip(label: label, selected: model.knownFoods.contains(id)) { model.toggleKnownFood(id) }
                        .disabled(model.inDiary.contains(id))
                }
            }
        case .question(let q):
            QuestionInput(question: q, profile: model.profile, allergens: model.allergens,
                          onSingle: { model.toggleSingle(q, $0) },
                          onMulti: { model.profile = model.profile.toggleMulti(q, $0) })
        }
    }

    private func next() {
        if isLast { model.finish() } else if let n = model.next(after: step) { path.append(n) }
    }
}

/// Ответ на вопрос профиля по его типу: SINGLE — плитки/строки, MULTI — чипы. Используется и в редактировании ребёнка.
struct QuestionInput: View {
    let question: ProfileQuestion
    let profile: ChildProfile
    let allergens: [Allergen]
    let onSingle: (String) -> Void
    let onMulti: (String) -> Void

    var body: some View {
        switch question.kind {
        case .single:
            VStack(spacing: 12) {
                ForEach(question.options, id: \.self) { code in
                    ChoiceRow(label: Labels.option(code).0, selected: profile.single(question) == code) { onSingle(code) }
                }
            }
        case .multi:
            FlowLayout(spacing: 8) {
                ForEach(Labels.multiOptions(question, allergens: allergens), id: \.0) { code, label in
                    MultiChoiceChip(label: label, selected: profile.multi(question).contains(code)) { onMulti(code) }
                }
            }
        }
    }
}

struct BirthDateFeedback: View {
    let date: LocalDate
    let name: String
    let sex: Sex?

    var body: some View {
        let today = LocalDate.today()
        Text(date > today ? L.s("onb_birth_date_in_future") : age(today))
            .appText(.bodyMedium)
            .foregroundStyle(date > today ? AppColors.alert : AppColors.inkMuted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private func age(_ today: LocalDate) -> String {
        let total = date.monthsUntil(today)
        let years = total / 12, months = total % 12
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let dative = UiLocale.language == .ru && !trimmed.isEmpty
            ? NameCases.inflect(trimmed, sex: sex, case: .dative) : nil
        let age: String
        if total == 0 {
            guard dative != nil else { return L.s("onb_birth_age_newborn") }
            age = L.s("onb_birth_age_under_month")
        } else if years == 0 {
            age = L.plural("months", months, months)
        } else {
            let yearText = L.plural("onb_birth_age_years", years, years)
            if months == 0 {
                age = yearText
            } else {
                let monthText = L.plural("months", months, months)
                guard dative != nil else { return L.s("onb_birth_age_mixed", yearText, monthText) }
                age = L.s("onb_birth_age_year_and_month", yearText, monthText)
            }
        }
        if let dative { return L.s("onb_birth_age_named", dative, age) }
        return L.s("onb_birth_age", age)
    }
}

/// Будущие даты недоступны. При первом открытии предлагаем дату полгода назад.
struct BirthDatePicker: View {
    @Binding var value: LocalDate?

    var body: some View {
        let today = LocalDate.today()
        let initial = today.minusMonths(6)
        AppCard(padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)) {
            DatePicker(L.s("child_birth_date"), selection: Binding(
                get: { (value ?? initial).toDate() },
                set: { value = LocalDate.today($0) }),
                       in: min(value ?? initial, today.minusMonths(48)).toDate()...today.toDate(), displayedComponents: .date)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.locale, UiLocale.locale)
                .tint(AppColors.primary)
        }
        .onAppear {
            if value == nil { value = initial }
        }
    }
}

extension LocalDate {
    /// Полдень этой даты в часовом поясе устройства — для системных пикеров.
    func toDate(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }
}
