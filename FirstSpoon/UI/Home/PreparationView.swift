import SwiftUI
import FirstSpoonCore

struct PreparationView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                SharedArt(name: "readiness_highchair").frame(height: 152)
                Text(L.s("rc_how_hint")).appText(.bodyLarge).foregroundStyle(AppColors.inkMuted)
                AppCard {
                    detail("chair", "tip", "chair")
                    Divider()
                    detail("table", "hint", "person.2.fill")
                    Divider()
                    detail("utensils", "tip", "fork.knife")
                }
            }.padding(screenPadding)
        }.appScreen().navigationTitle(L.s("rc_how"))
        .onAppear { Analytics.track(.readinessAction(action: "preparation_opened")) }
    }

    private func detail(_ key: String, _ hint: String, _ icon: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).foregroundStyle(AppColors.primary).frame(width: 26)
            VStack(alignment: .leading, spacing: 6) {
                Text(L.s("rc_" + key)).appText(.titleMedium)
                Text(L.s("rc_" + key + "_" + hint)).appText(.bodyLarge)
            }
        }
    }
}

struct ReadinessArt: View {
    let code: String
    var body: some View {
        if code == "not_yet" {
            Image("ic_entry_waiting").resizable().scaledToFit()
        } else {
            let suffix = ["too_early": "calendar_heart", "check": "doctor", "observe": "observe", "ready": "ready"]
            SharedArt(name: "readiness_" + (suffix[code] ?? "first_meal"))
        }
    }
}

struct MilestoneSwitch: View {
    @Environment(AppContainer.self) private var app
    let child: Child
    @State private var failed = false
    var body: some View {
        if let day = child.birthDate?.plusMonths(6) {
            let enabled = child.profile.answers["six_month_reminder"] != "false"
            AppCard {
                if app.reminderSettings.enabled {
                    Toggle(L.s("rc_remind", UiLocale.dayMonth(day)), isOn: Binding(get: { enabled }, set: update)).appText(.titleMedium)
                    Text(L.s(enabled ? "rc_remind_on" : "rc_remind_off")).appText(.bodyMedium)
                } else {
                    Text(L.s("rc_remind_global")).appText(.bodyLarge)
                    Button(L.s("rc_remind_enable")) { app.reminderSettings.setEnabled(true) }.appText(.labelLarge)
                }
                if failed { Text(L.s("rc_error")).appText(.bodyMedium).foregroundStyle(AppColors.alert) }
            }
        }
    }
    private func update(_ enabled: Bool) {
        guard let current = app.diary.activeChild, current.id == child.id else { return }
        var values = current.profile.answers
        values["six_month_reminder"] = String(enabled)
        do {
            _ = try app.diary.saveChild(id: current.id, name: current.name, birthDate: current.birthDate,
                                        sex: current.sex, profile: ChildProfile(values))
            failed = false
            Analytics.track(.readinessAction(action: enabled ? "reminder_enabled" : "reminder_disabled"))
        } catch { failed = true }
    }
}

struct ReadinessOverview: View {
    @Environment(\.mainVisible) private var mainVisible
    let child: Child
    let count: Int
    let open: () -> Void
    var body: some View {
        let early = child.birthDate.map { LocalDate.today() < $0.plusMonths(6) } ?? false
        let code = ReadinessCheck.outcome(child.profile.answers, early: early, started: count > 0)
        let term = child.profile.answers["born_at_term"]
        let hint = term == "not_sure" ? "rc_term_check" : term == "no" ? "rc_premature" : early ? "rc_early_food" : "rc_swallow_check"
        let titles = ["check":"rc_doctor","too_early":"rc_wait","not_yet":"rc_skills","observe":"rc_unsure"]
        let hints = ["check":hint,"not_yet":"rc_skills_hint","observe":"rc_unsure_hint"]
        AppCard {
            HStack(spacing: 12) {
                ReadinessArt(code: code ?? "first").frame(width: 76, height: 76)
                Text(L.s(titles[code ?? ""] ?? (early ? "rc_young" : count == 0 ? "rc_zero" : "rc_title")))
                    .appText(.titleLarge)
            }
            if code == "too_early", let birth = child.birthDate {
                Text(L.s("rc_when", UiLocale.dayMonthYear(birth.plusMonths(6))))
            } else if let key = hints[code ?? ""] {
                Text(L.s(key))
            } else {
                Text(early ? L.s("rc_young_hint") : L.s(count == 0 ? "rc_zero_hint" : "rc_two", child.name))
            }
            AppButton(L.s(code != nil ? "rc_result" : early ? "rc_date" : "rc_check"), kind: .soft, action: open)
        }.appText(.bodyLarge)
        .onChange(of: mainVisible, initial: true) {
            if mainVisible { Analytics.track(.readinessAction(action: "card_shown")) }
        }
        if code == "too_early" { MilestoneSwitch(child: child) }
    }
}
