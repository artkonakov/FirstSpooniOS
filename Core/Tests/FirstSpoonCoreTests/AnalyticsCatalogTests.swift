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
        for n in names where n != "COMPLETED_REGISTRATION" { XCTAssertNotNil(n.range(of: "^[a-z][a-z0-9_]{1,63}$", options: .regularExpression), n) }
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
            .onboardingStep(step: "name"), .onboardingBackToWelcome, .onboardingCompleted(readiness: .ready, knownFoods: [], inDiary: []),
            .onboardingPreparationStarted, .onboardingPreparationCompleted, .readyMarked, .childAdded, .entryAdded(food: .custom), .productMarked(mark: .known), .customProductAdded,
            .feedingHandoff(action: "preview_opened"), .recommendationRecord, .recommendationOther, .statsOpened,
            .diaryExported(photos: "none"), .entryPhotoAdded, .childPhotoSet, .customProductPhotoSet, .networkBlockedShown,
            .paywallSkipped(reason: .unavailable), .paywallOpened(source: "profile"), .purchaseStarted(product: "p"), .purchaseCompleted(product: "p"), .purchaseFailed(product: "p"), .restoreTapped,
            .completedRegistration,
            .onboardingOptionSaved(option: .sex(.male)),
            .recipeMealSaved(editing: false, ingredients: 1, meal: nil, amount: nil),
            .readinessOpened(source: "home"),
            .readinessStep(position: 1),
            .readinessAction(action: "completed"),
            .paywallClosed(source: "profile"),
            .testPlusStarted,
            .testPlusExpired,
            .premiumFeatureUsed(feature: "pdf", access: "subscription"),
            .premiumFeatureLocked(feature: "article"),
            .firstEntryAdded,
            .secondFeedingDay,
            .firstProductIntroduced,
            .entryFormOpened(source: "edit"),
            .entryFormAbandoned(source: "edit"),
            .entrySaveFailed(source: "edit"),
            .recommendationShown,
            .recommendationOpened,
            .articleOpened(article: "start"),
            .articleRead(article: "start"),
            .recipeOpened(recipe: "pear"),
            .catalogSearch,
            .catalogSearchEmpty,
            .catalogFilterUsed(filter: "all"),
            .notificationPermissionResult(granted: true),
            .reminderEnabled,
            .reminderSentOnboarding,
            .reminderOpenedOnboarding,
            .reminderSent(kind: "series"),
            .reminderOpened(kind: "series"),
            .loginCodeRequested(link: true),
            .loginCodeFailed(link: true, stage: "request"),
            .loginCodeResent(link: true),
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
            "MAIN_EVENT",
            "purchase_cancelled",
            "purchase_revenue",
            "restore_finished",
            "paywall_load_failed",
            "paywall_offer_selected",
            "trial_started",
            "serving_guide_opened",
        ]
        XCTAssertEqual((AnalyticsEvent.allNames + androidOnlyEvents).sorted(), names.sorted(),
                       "общий каталог или список событий только для Android изменился")
    }

    func testPreparationResumesWithoutRestarting() {
        var preparation = OnboardingPreparation()
        let start = ContinuousClock.now
        XCTAssertEqual(preparation.start(at: start), start + .seconds(5))
        XCTAssertEqual(preparation.start(at: start + .seconds(3)), start + .seconds(5))
        XCTAssertEqual(AnalyticsEvent.onboardingPreparationCompleted.params, ["destination": .string("home")])
    }

    func testPaywallAndChatAttribution() {
        XCTAssertEqual(AnalyticsEvent.paywallSkipped(reason: .unavailable).params, ["reason": .string("unavailable")])
        for source in ["home", "profile", "pdf", "article", "assistant"] {
            XCTAssertEqual(AnalyticsEvent.paywallOpened(source: source).params, ["source": .string(source)])
            XCTAssertEqual(AnalyticsEvent.paywallClosed(source: source).params, ["source": .string(source)])
        }
        XCTAssertEqual(AnalyticsEvent.assistantOpened(source: .home).params, ["source": .string("tabs")])
        XCTAssertEqual(AnalyticsEvent.premiumFeatureUsed(feature: "assistant", access: "trial").params,
                       ["feature": .string("assistant"), "access": .string("trial")])
    }

    func testTrackReachesTrackersWithParams() {
        final class Fake: AnalyticsTracker, @unchecked Sendable { var seen: [AnalyticsEvent] = []; func track(_ e: AnalyticsEvent) { seen.append(e) } }
        let fake = Fake()
        Analytics.install([fake])
        Analytics.track(.login(fromGuest: true))
        XCTAssertEqual(fake.seen, [.login(fromGuest: true)])
        XCTAssertEqual(fake.seen.first?.params, ["from_guest": .bool(true)])
        XCTAssertEqual(AnalyticsEvent.productMarked(mark: .allergy).params, ["mark": .string("allergy")])
        XCTAssertEqual(AnalyticsEvent.onboardingCompleted(readiness: .notYet, knownFoods: ["broccoli", "apple", "egg-yolk", "private"], inDiary: ["apple"]).params,
                       ["readiness": .string("not_yet"), "known_foods": .int(3),
                        "food_broccoli": .bool(true), "food_egg-yolk": .bool(true)])
    }

    func testNoTrackersNothingHappens() { Analytics.track(.guestStarted) }
}
