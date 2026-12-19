import SwiftUI
import FirstSpoonCore

extension DiaryRepository {
    var triedCount: Int {
        Set(entries.filter(\.isTrial).map(\.productId)).union(marks.filter { $0.value == .known }.keys).count
    }
}

struct ReadinessView: View {
    private struct FormIdentity: Hashable {
        let id: String
        let birth: LocalDate?
        let started: Bool
    }

    @Environment(AppContainer.self) private var app
    var body: some View {
        if let child = app.diary.activeChild {
            let started = app.diary.triedCount > 0
            ReadinessForm(child: child, started: started)
                .id(FormIdentity(id: child.id, birth: child.birthDate, started: started))
        }
    }
}

private struct ReadinessForm: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    let child: Child
    let started: Bool
    @State private var index = 0
    @State private var answers: [String:String] = [:]
    @State private var result: String?
    @State private var error = false
    @State private var remind = true
    @State private var loaded = false
    private var early: Bool { child.birthDate.map { LocalDate.today() < $0.plusMonths(6) } ?? false }
    private var questions: [String] { ReadinessCheck.questions(early: early, started: started) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let birth = child.birthDate {
                    if let result {
                        ReadinessArt(code: result).frame(height: 132).frame(maxWidth: .infinity)
                        summary(result, milestone: birth.plusMonths(6))
                        AppButton(L.s("rc_edit"), kind: .soft) { Analytics.track(.readinessAction(action: "edit_started")); self.result = nil; index = 0 }
                        AppButton(L.s(result == "ready" && !started ? "rc_first" : "rc_home")) {
                            Analytics.track(.readinessAction(action: "return_home"))
                            nav.path = []
                            app.returnHome = UUID()
                        }
                    } else {
                        let key = questions[index]
                        let prefix = "rc_" + ["term","head","sit","reach","interest","swallow"][index]
                        StepIndicator(current: index, total: questions.count)
                        QuestionHeader(title: index == 0 ? L.s(prefix) : L.s(prefix, child.name), hint: L.s(prefix + "_hint"))
                        ForEach(["yes","no","not_sure"], id: \.self) { code in
                            let label = L.s(prefix + "_" + (code == "not_sure" ? "unknown" : code))
                            Button { answers[key] = code } label: {
                                HStack {
                                    Text(label).font(AppFont.bodyLarge).foregroundStyle(AppColors.ink).multilineTextAlignment(.leading)
                                }.frame(maxWidth: .infinity, minHeight: 32).padding().background(answers[key] == code ? AppColors.primarySoft : AppColors.surface, in: RoundedRectangle(cornerRadius: 18))
                            }
                            .accessibilityAddTraits(answers[key] == code ? .isSelected : [])
                        }
                        if error { Text(L.s("rc_error")).foregroundStyle(AppColors.alert) }
                    }
                } else {
                    Text(L.s("rc_missing"))
                    AppButton(L.s("rc_add_birth")) { Analytics.track(.readinessAction(action: "edit_profile")); nav.open(.child(child.id)) }
                }
            }.padding(screenPadding)
        }
        .id(index)
        .bottomAction {
            if child.birthDate != nil && result == nil {
                AppButton(L.s(index == questions.count - 1 ? "rc_view" : "onb_next"), enabled: answers[questions[index]] != nil) {
                    if index + 1 < questions.count { index += 1 } else { save() }
                }.padding(.horizontal, screenPadding).padding(.vertical, 8)
            }
        }
        .navigationBarBackButtonHidden(index > 0 && result == nil)
        .toolbar {
            if index > 0 && result == nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button { index -= 1 } label: { Image("ic_arrow_back") }.accessibilityLabel(L.s("back"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { nav.back() } label: { Image("ic_close") }.accessibilityLabel(L.s("close"))
                }
            }
        }
        .appScreen().navigationTitle(L.s(result == nil ? "rc_title" : "rc_result")).navigationBarTitleDisplayMode(.inline)
        .onChange(of: index) {
            if result == nil && index < questions.count { Analytics.track(.readinessStep(position: index + 1)) }
        }
        .onChange(of: result) {
            if result != nil { Analytics.track(.readinessAction(action: "result_shown")) }
        }
        .onDisappear {
            if result == nil { Analytics.track(.readinessAction(action: "closed")) }
        }
        .onAppear {
            if !loaded && child.birthDate != nil {
                loaded = true
                answers = child.profile.answers
                remind = answers["six_month_reminder"] != "false"
                result = ReadinessCheck.outcome(answers, early: early, started: started)
                if result == nil {
                    Analytics.track(.readinessAction(action: "started"))
                    Analytics.track(.readinessStep(position: 1))
                }
            }
        }
    }

    @ViewBuilder private func summary(_ outcome: String, milestone: LocalDate) -> some View {
        let term = answers["born_at_term"]
        switch outcome {
        case "ready":
            ScreenTitle(text: L.s(started ? "rc_started" : "rc_ready"), subtitle: L.s("rc_ready_hint"))
            Text(L.s(answers["food_interest"] == "yes" ? "rc_watch" : "rc_interest_wait")).font(.headline)
            Text(L.s("rc_watch_hint"))
        case "too_early":
            ScreenTitle(text: L.s("rc_early"), subtitle: L.s("rc_when", UiLocale.dayMonthYear(milestone)))
            MilestoneSwitch(child: child)
        case "check":
            let hint = term == "not_sure" ? "rc_term_check" : term == "no" ? "rc_premature" : early ? "rc_early_food" : "rc_swallow_check"
            ScreenTitle(text: L.s("rc_doctor"), subtitle: L.s(hint))
            Text(L.s("rc_ask")).font(.headline)
            Text(L.s(term == "yes" ? "rc_ask_trials" : "rc_ask_term"))
        default:
            let key = outcome == "observe" ? "rc_unsure" : "rc_skills"
            ScreenTitle(text: L.s(key), subtitle: L.s(key + "_hint"))
            Text(L.s(started ? "rc_retry_started" : "rc_retry_hint"))
        }
    }

    private func save() {
        guard let current = app.diary.activeChild, current.id == child.id,
              let outcome = ReadinessCheck.outcome(answers, early: early, started: started) else { return }
        var values = current.profile.answers
        for key in ReadinessCheck.keys { values[key] = questions.contains(key) ? answers[key] : nil }
        values["six_month_reminder"] = String(remind)
        do {
            _ = try app.diary.saveChild(id: current.id, name: current.name, birthDate: current.birthDate,
                                        sex: current.sex, profile: ChildProfile(values).withReadiness(outcome))
            if outcome == "ready" { Analytics.track(.readyMarked) }
            Analytics.track(.readinessAction(action: "completed"))
            result = outcome
        } catch { self.error = true; Analytics.track(.readinessAction(action: "save_failed")) }
    }
}
