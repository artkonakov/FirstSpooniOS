import XCTest
@testable import FirstSpoonCore

final class ParentReviewRulesTests: XCTestCase {
    private typealias K = RecTestKit
    private let day = RecTestKit.today
    private func refused(_ ago: Int, _ product: String = "broccoli") -> DiaryEntry {
        var entry = K.entry(product, ago, .unknown)
        entry.amount = .refused
        return entry
    }
    private func rec(_ history: [DiaryEntry], after days: Int = 0) -> Recommendation {
        RecommendationEngine.recommend(K.ctx(entries: history, today: day.plusDays(days))).recommendation
    }

    func testThreeDatesEvenAfterBackdatingOrDeletion() {
        let morning = [K.entry("a", 0), K.entry("a", 0), K.entry("a", 0)]
        let twoDays = morning + [K.entry("a", 1)]
        XCTAssertEqual(FeedingRules.progressOf("a", morning).tries, 1)
        XCTAssertEqual(FeedingRules.progressOf("a", twoDays).status, .inProgress)
        XCTAssertEqual(FeedingRules.progressOf("a", twoDays + [K.entry("a", 2)]).status, .introduced)
        XCTAssertEqual(FeedingRules.progressOf("a", twoDays + [K.entry("a", 1, .unsure)]).status, .reaction)
        XCTAssertEqual(FeedingStats.build(entries: morning, marks: [:], today: day).months.first?.totalTries, 3)
    }

    func testRefusalPairDefersNewAndStartedUntilSeventhDay() {
        for start in [[], [K.entry("broccoli", 3)]] {
            let history = start + [refused(1), refused(0)]
            XCTAssertEqual(rec(history).kindName, "Done")
            for offset in 1...6 { XCTAssertNotEqual(rec(history, after: offset).productId, "broccoli") }
            XCTAssertEqual(rec(history, after: 7).productId, "broccoli")
            XCTAssertEqual(rec(history + [K.entry("broccoli", 0)], after: 1).productId, "broccoli")
            XCTAssertEqual(rec(start + [refused(0)], after: 1).productId, "broccoli")
        }
        let history = [refused(0), K.entry("broccoli", 1), refused(2)]
        XCTAssertEqual(rec(history, after: 1).productId, "broccoli")
    }

    func testKnownAllergenOnOwnFoodAndSkipReason() {
        var context = K.ctx(profile: ["known_allergens": "milk"], entries: [K.entry("own", 1)])
        context.products.append(Product(id: "own", categoryId: "custom", name: "Пюре", minAgeMonths: 6,
            allergens: ["milk"], description: "", firstServing: "", isCustom: true, allergenIds: ["milk"]))
        XCTAssertNotEqual(RecommendationEngine.recommend(context).recommendation.productId, "own")
        context.child = K.child(7)
        XCTAssertEqual(RecommendationEngine.recommend(context).recommendation.productId, "own")
        context.entries = []
        context.skipped = Set(K.catalog.map(\.id))
        XCTAssertEqual(RecommendationEngine.recommend(context).recommendation.reasons.first?.code, .SKIPPED)
        context.marks = Dictionary(uniqueKeysWithValues: K.catalog.map { ($0.id, .excluded) })
        XCTAssertEqual(RecommendationEngine.recommend(context).recommendation.reasons.first?.code, .NOTHING_LEFT)
    }

    func testDayCompleteSuppressesPlannedAndDueReminders() {
        func input(_ entries: [DiaryEntry]) -> ReminderInput {
            ReminderInput(now: day.atTime(9, 0), enabled: true, onboardedAt: day.minusDays(2).atTime(10, 0),
                childName: "А", entries: entries, marks: ["pear": .known], productNames: [:],
                recommendationContext: K.ctx(entries: entries, marks: ["pear": .known]))
        }
        for rows in [[refused(0)], [K.entry("broccoli", 1), refused(0)],
                     [K.entry("broccoli", 1), K.entry("broccoli", 2), K.entry("apple", 0)]] {
            var reminder = input(rows)
            XCTAssertEqual(ReminderRules.plan(reminder).first?.fireAt.date, day.plusDays(1))
            reminder.now = day.atTime(10, 0)
            XCTAssertTrue(ReminderRules.due(reminder).isEmpty)
        }
        XCTAssertEqual(ReminderRules.plan(input([K.entry("broccoli", 1), refused(0, "pear")])).first?.fireAt.date, day)
        XCTAssertTrue(ReminderRules.plan(input([K.entry("broccoli", 2), refused(1), refused(0)])).isEmpty)
    }
}
