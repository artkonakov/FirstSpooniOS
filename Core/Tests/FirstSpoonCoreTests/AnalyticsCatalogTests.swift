import XCTest
@testable import FirstSpoonCore

/// Каталог событий совпадает с документацией и общим каталогом Android. Трекеры получают события.
final class AnalyticsCatalogTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    override func tearDown() { Analytics.install([]) }

    func testNamesAreUniqueSnakeCase() {
        let names = AnalyticsEvent.allNames
        XCTAssertFalse(names.isEmpty)
        XCTAssertEqual(names.count, Set(names).count, "повторяющиеся имена")
        for n in names { XCTAssertNotNil(n.range(of: "^[a-z][a-z0-9_]{1,63}$", options: .regularExpression), n) }
    }

    func testEveryEventIsDocumentedAndEveryDocumentedEventExists() throws {
        let doc = try String(contentsOf: root.appendingPathComponent("docs/analytics.md"), encoding: .utf8)
        let re = try NSRegularExpression(pattern: "(?m)^\\| `([^`]+)` \\|")
        let docNames = re.matches(in: doc, range: NSRange(doc.startIndex..., in: doc))
            .map { String(doc[Range($0.range(at: 1), in: doc)!]) }
        XCTAssertEqual(AnalyticsEvent.allNames.sorted(), docNames.sorted(),
                       "docs/analytics.md и AnalyticsEvent расходятся — добавьте/уберите строку в таблице «События»")
    }

    /// Имена у каждого case совпадают со списком `allNames` (новый case не забыт в списке).
    func testAllNamesCoverCases() {
        let samples: [AnalyticsEvent] = [
            .entryUpdated(food: .custom), .entryDeleted(food: .custom), .entryReactionChanged(food: .custom),
            .productOpened(food: .custom), .productFavoriteChanged(food: .custom, liked: true),
            .productMarkRemoved(food: .custom), .customProductDeleted, .onboardingOptionChanged(option: .sex(.female), selected: true),
            .assistantOpened(source: .home), .assistantHistoryOpened, .assistantChatCreated, .assistantChatSelected, .assistantChatDeleted,
            .assistantMessageSent, .assistantReplyReceived, .assistantRequestFailed(reason: .network), .assistantRequestStopped,
            .assistantAnswerCopied, .assistantShareOpened, .deviceSessionsFailed(operation: .list),
            .diarySyncEnabled, .diarySyncDisabled, .deviceSessionsOpened, .deviceSessionRevoked,
            .themeChanged(mode: .dark), .legalDocumentOpened(document: .privacy), .assistantSourceOpened, .assistantRetried,
            .assistantFeedbackTapped(vote: .like),
            .welcomeShown, .guestStarted, .login(fromGuest: true), .emailLinked, .logout, .accountDeleted,
            .onboardingStep(step: "name"), .onboardingBackToWelcome, .onboardingCompleted(readiness: .ready, knownFoods: 0), .readyMarked, .childAdded, .entryAdded(food: .custom), .productMarked(mark: .known), .customProductAdded,
            .recommendationRecord, .recommendationOther, .statsOpened,
            .diaryExported(photos: "none"), .entryPhotoAdded, .childPhotoSet, .customProductPhotoSet, .networkBlockedShown,
            .paywallOpened, .purchaseStarted(product: "p"), .purchaseCompleted(product: "p"), .purchaseFailed(product: "p"), .restoreTapped,
        ]
        XCTAssertEqual(samples.map(\.name), AnalyticsEvent.allNames)
    }

    /// Сверяем общий каталог и явно перечисляем события, которые пока есть только в Android.
    func testSharedNamesMatchAndroid() throws {
        let android = root.deletingLastPathComponent()
            .appendingPathComponent("FirstSpoon Android/app/src/main/java/com/firstspoon/app/core/analytics/AnalyticsEvent.kt")
        guard let source = try? String(contentsOf: android, encoding: .utf8) else { throw XCTSkip("нет Android-проекта рядом") }
        let re = try NSRegularExpression(pattern: "AnalyticsEvent\\(\"([^\"]+)\"")
        let names = re.matches(in: source, range: NSRange(source.startIndex..., in: source))
            .map { String(source[Range($0.range(at: 1), in: source)!]) }
        let androidOnlyEvents = [
            "COMPLETED_REGISTRATION", "MAIN_EVENT", "onboarding_option_saved", "recipe_meal_saved",
            "purchase_cancelled", "purchase_revenue", "restore_finished", "feeding_handoff",
            "readiness_opened", "readiness_step", "readiness_action",
            "paywall_closed", "paywall_load_failed", "paywall_offer_selected",
            "paywall_skipped", "trial_started", "test_plus_started",
            "test_plus_expired", "premium_feature_used", "premium_feature_locked",
            "first_entry_added", "second_feeding_day", "first_product_introduced",
            "entry_form_opened", "entry_form_abandoned", "entry_save_failed",
            "recommendation_shown", "recommendation_opened", "article_opened",
            "article_read", "recipe_opened", "catalog_search",
            "catalog_search_empty", "catalog_filter_used", "serving_guide_opened",
            "notification_permission_result", "reminder_enabled", "reminder_sent_onboarding",
            "reminder_opened_onboarding", "reminder_sent", "reminder_opened",
            "login_code_requested", "login_code_failed", "login_code_resent",
        ]
        XCTAssertEqual((AnalyticsEvent.allNames + androidOnlyEvents).sorted(), names.sorted(),
                       "общий каталог или список событий только для Android изменился")
    }

    func testTrackReachesTrackersWithParams() {
        final class Fake: AnalyticsTracker, @unchecked Sendable { var seen: [AnalyticsEvent] = []; func track(_ e: AnalyticsEvent) { seen.append(e) } }
        let fake = Fake()
        Analytics.install([fake])
        Analytics.track(.login(fromGuest: true))
        XCTAssertEqual(fake.seen, [.login(fromGuest: true)])
        XCTAssertEqual(fake.seen.first?.params, ["from_guest": .bool(true)])
        XCTAssertEqual(AnalyticsEvent.productMarked(mark: .allergy).params, ["mark": .string("allergy")])
        XCTAssertEqual(AnalyticsEvent.onboardingCompleted(readiness: .notYet, knownFoods: 3).params,
                       ["readiness": .string("not_yet"), "known_foods": .int(3)])
    }

    func testNoTrackersNothingHappens() { Analytics.track(.guestStarted) }
}
