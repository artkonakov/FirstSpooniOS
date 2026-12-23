import Foundation
import UserNotifications
import FirstSpoonCore

/// Напоминания **вычисляются из данных**, а не ставятся по событиям: `ReminderRules.plan` (Core, unit-тесты) →
/// здесь сравниваем с запросами UNUserNotificationCenter (один запрос на `ReminderKind`, id = kind) и заменяем/снимаем.
/// Пересчёт — на любое изменение данных, настроек и при старте.
@MainActor
final class ReminderScheduler {
    private let center = UNUserNotificationCenter.current()
    private let settings: ReminderSettings
    private let onboarding: OnboardingStore
    private let diary: DiaryRepository
    private let catalog: CatalogRepository
    private let accountStarted: () -> Bool
    private var lastPlan: [PlannedReminder]?

    init(settings: ReminderSettings, onboarding: OnboardingStore, diary: DiaryRepository, catalog: CatalogRepository,
         accountStarted: @escaping () -> Bool) {
        self.settings = settings
        self.onboarding = onboarding
        self.diary = diary
        self.catalog = catalog
        self.accountStarted = accountStarted
    }

    /// Что должно стоять сейчас (и для debug-экрана).
    func plan(now: LocalDateTime = .now(), due: Bool = false) -> [PlannedReminder] {
        guard accountStarted(), let child = diary.activeChild else { return [] }
        let onboardedAt = onboarding.done ? onboarding.doneAt.map { LocalDateTime.now($0) } : nil
        let input = ReminderInput(
            now: now, enabled: settings.enabled, onboardedAt: onboardedAt, childName: child.name,
            entries: diary.entries, marks: diary.marks,
            productNames: Dictionary(catalog.catalog.products.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }),
            // Пока малыш не готов к прикорму, «Начнём прикорм?» не шлём.
            readyForNewFoods: FeedingReadiness.canOfferNewFoods(FeedingReadiness.current(
                birthDate: child.birthDate, profile: child.profile,
                started: FeedingReadiness.started(entries: diary.entries, marks: diary.marks), today: now.toLocalDate())),
            blockedProducts: Set(catalog.catalog.products.filter { $0.containsKnownAllergen(child.profile.knownAllergens) }.map(\.id)),
            recommendationContext: RecommendationContext(today: now.toLocalDate(), child: child,
                products: catalog.catalog.products, entries: diary.entries, marks: diary.marks, favorites: diary.favorites)
        )
        return due ? ReminderRules.due(input) : ReminderRules.plan(input)
    }

    private var revision = 0

    func cancelDraftReminder() {
        revision += 1
        center.removePendingNotificationRequests(withIdentifiers: ["onboarding"])
        center.removeDeliveredNotifications(withIdentifiers: ["onboarding"])
    }

    func stepShown() {
        revision += 1
        let current = revision
        Task {
            guard await canPost(), revision == current, settings.enabled, accountStarted(),
                  diary.children.isEmpty, !onboarding.done, !UserDefaults.standard.bool(forKey: "ever_onboarded") else { return }
            if let previous = UserDefaults.standard.object(forKey: "draft_due") as? Date, previous <= Date() { return }
            let target = LocalDateTime.now(Date().addingTimeInterval(86400))
            guard let due = ReminderRules.schedule(target, now: .now()).toDate() else { return }
            let content = UNMutableNotificationContent()
            content.title = L.s("notif_onboarding_title")
            content.body = L.s("notif_onboarding_body")
            content.sound = .default
            let request = UNNotificationRequest(identifier: "onboarding", content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, due.timeIntervalSinceNow), repeats: false))
            do {
                try await center.add(request)
                UserDefaults.standard.set(due, forKey: "draft_due")
            } catch { return }
        }
    }

    private func milestones() {
        let current = diary.children.filter { !diary.hasTriedFoods($0.id) }
        let enabled = settings.enabled && accountStarted() && onboarding.done
        Task {
            let previous = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("six_month:") }
            guard current == diary.children.filter({ !diary.hasTriedFoods($0.id) }), enabled == (settings.enabled && accountStarted() && onboarding.done) else { return }
            center.removePendingNotificationRequests(withIdentifiers: previous.map(\.identifier))
            guard enabled else { return }
            for child in current {
                guard let birth = child.birthDate, child.profile.answers["born_at_term"] == "yes",
                      child.profile.feedingReadiness == "too_early", child.profile.answers["six_month_reminder"] != "false",
                      let date = birth.plusMonths(6).atTime(LocalTime(9,0)).toDate(), date > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = L.s("rc_notification")
                content.body = L.s("rc_notification_body")
                content.sound = .default
                content.userInfo = ["child": child.id]
                let parts = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute], from: date)
                try? await center.add(UNNotificationRequest(identifier: "six_month:" + child.id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }

    private var lastChild: String?
    func refresh() {
        milestones()
        if onboarding.done || !settings.enabled || !accountStarted() { cancelDraftReminder() }
        let plan = plan()
        guard plan != lastPlan || lastChild != diary.activeChild?.id else { return }
        lastChild = diary.activeChild?.id
        lastPlan = plan
        let ids = Set(plan.map(\.id))
        center.removePendingNotificationRequests(withIdentifiers: ReminderKind.allCases.map(\.rawValue).filter { !ids.contains($0) })
        for reminder in plan {
            guard let date = reminder.fireAt.toDate() else { continue }
            let content = Self.content(reminder)
            content.userInfo["child"] = diary.activeChild?.id
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let request = UNNotificationRequest(identifier: reminder.id, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
            center.add(request)
        }
    }

    /// Системный запрос разрешения — один раз, при первом попадании в приложение после онбординга.
    func askPermissionOnce() {
        guard !settings.permissionAsked else { return }
        settings.permissionAsked = true
        Task {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            Analytics.track(.notificationPermissionResult(granted: granted))
            lastPlan = nil
            refresh()
        }
    }

    func canPost() async -> Bool {
        let s = await center.notificationSettings()
        return s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
    }

    static func content(_ r: PlannedReminder) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        switch r.kind {
        case .firstEntry:
            c.title = L.s("notif_first_entry_title")
            c.body = L.s("notif_first_entry_text")
        case .continueSeries:
            c.title = L.s("notif_series_title")
            c.body = r.productNames.count == 1
                ? L.s("notif_series_text_one")
                : L.s("notif_series_text_many", r.productNames.joined(separator: ", "))
        }
        c.sound = .default
        c.userInfo = ["kind": r.kind.rawValue, "product_id": r.productIds.first ?? ""]
        return c
    }
}

@MainActor @Observable
final class ReminderInbox {
    static let shared = ReminderInbox()
    struct Tap {
        let id = UUID()
        let kind: String
        let child: String?
        let product: String?
    }
    // A background delivery is observable only while it is in Notification Center or on tap.
    func observe(_ notification: UNNotification) {
        let key = "observed_local_deliveries"
        let stamp = notification.request.identifier + "/" + String(notification.date.timeIntervalSince1970)
        let seen = UserDefaults.standard.stringArray(forKey: key) ?? []
        guard !seen.contains(stamp) else { return }
        UserDefaults.standard.set(Array((seen + [stamp]).suffix(128)), forKey: key)
        let kind = notification.request.identifier
        if kind.hasPrefix("six_month:") { Analytics.track(.readinessAction(action: "notification_posted")) }
        if kind == "onboarding" { Analytics.track(.reminderSentOnboarding) }
        if let reminder = ReminderKind(rawValue: kind) { Analytics.track(.reminderSent(kind: reminder.rawValue.lowercased())) }
    }

    var pending: Tap?
    var editing = false
    var protectedStacks: Set<UUID> = []
}
