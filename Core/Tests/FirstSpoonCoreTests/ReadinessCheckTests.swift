import XCTest
import FirstSpoonCore

final class ReadinessCheckTests: XCTestCase {
    let today = LocalDate(2026, 12, 17)
    let term = ["born_at_term": "yes"]

    func testQuestionsAndMilestone() {
        XCTAssertEqual(ReadinessCheck.questions(early: true, started: false), ["born_at_term"])
        XCTAssertEqual(ReadinessCheck.questions(early: false, started: false).count, 5)
        XCTAssertEqual(ReadinessCheck.questions(early: false, started: true).last, "swallows_food")
        XCTAssertEqual(ReadinessCheck.outcome(term, early: true, started: false), "too_early")
        XCTAssertEqual(ReadinessCheck.outcome(term, early: true, started: true), "check")
        XCTAssertNil(ReadinessCheck.outcome(term, early: false, started: false))
        XCTAssertEqual(ReadinessCheck.outcome(["born_at_term": "no"], early: false, started: false), "check")
    }

    func testSkillsInterestAndSwallowing() {
        var answers = Dictionary(uniqueKeysWithValues: ReadinessCheck.keys.map { ($0, "yes") })
        func outcome() -> String? { ReadinessCheck.outcome(answers, early: false, started: true) }
        answers["food_interest"] = "no"
        XCTAssertEqual(outcome(), "ready")
        answers["brings_to_mouth"] = "not_sure"
        XCTAssertEqual(outcome(), "observe")
        answers["head_control"] = "no"
        XCTAssertEqual(outcome(), "not_yet")
        answers["swallows_food"] = "not_sure"
        XCTAssertEqual(outcome(), "check")
    }

    func testPendingDoesNotAssumeReadiness() {
        let pending = ChildProfile().withReadiness("pending")
        for started in [false, true] {
            let result = FeedingReadiness.current(birthDate: today.minusMonths(6), profile: pending, started: started, today: today)
            XCTAssertEqual(FeedingReadiness.canOfferNewFoods(result), started)
        }
        XCTAssertEqual(AnalyticsEvent.onboardingCompleted(readiness: nil, knownFoods: [], inDiary: []).params["readiness"], .string("pending"))
        XCTAssertEqual(AnalyticsEvent.readinessStep(position: 2).params, ["position": .int(2)])
    }

    func testRefusalPostponesWithoutProgress() {
        let food = Product(id: "broccoli", categoryId: "vegetables", name: "Broccoli", minAgeMonths: 6,
                           allergens: [], description: "", firstServing: "")
        let entry = DiaryEntry(id: "1", productId: food.id, date: today, amount: .refused, reaction: .unknown)
        XCTAssertFalse(FeedingReadiness.started(entries: [entry], marks: [:]))
        XCTAssertTrue(FeedingRules.progressByProduct([entry]).isEmpty)
        let child = Child(id: "1", name: "A", birthDate: today.minusMonths(7))
        func recommendation(_ date: LocalDate) -> Recommendation {
            RecommendationEngine.recommend(.init(today: date, child: child, products: [food], entries: [entry])).recommendation
        }
        guard case .done(let next, _) = recommendation(today) else { return XCTFail("Expected a pause") }
        XCTAssertEqual(next, food.id)
        XCTAssertEqual(recommendation(today.plusDays(1)).productId, food.id)
    }
}

extension ReadinessCheckTests {
    func testDiaryPreservesLegacyAnswers() {
        let legacy = ChildProfile(["head_control": "yes"])
        XCTAssertEqual(ReadinessCheck.forDiary(legacy), legacy)
        XCTAssertEqual(ReadinessCheck.forDiary(ChildProfile()).feedingReadiness, "pending")
    }

    func testReminderOnlyOpensCurrentRecommendation() {
        let child = Child(id: "1", name: "Test")
        let current = Recommendation.continueSeries(productId: "pear", tries: 1, reasons: [])
        func resolve(_ id: String, _ product: String, _ rec: Recommendation?) -> ReminderDestination {
            .resolve(kind: "CONTINUE_SERIES", childID: id, productID: product, active: child, recommendation: rec, today: today, due: [PlannedReminder(kind: .continueSeries, fireAt: today.atTime(LocalTime(10,0)), childName: "Test", productIds: ["pear"])])
        }
        XCTAssertEqual(resolve("1", "pear", current), .product("pear"))
        XCTAssertEqual(resolve("2", "pear", current), .home)
        XCTAssertEqual(resolve("1", "apple", current), .home)
        XCTAssertEqual(resolve("1", "pear", .done(nextProductId: "pear", reasons: [])), .home)
        XCTAssertEqual(resolve("1", "pear", nil), .home)
    }

    func testMilestoneReminderRechecksAgeAndPreference() {
        func resolve(_ months: Int, _ enabled: Bool) -> ReminderDestination {
            let profile = ChildProfile(["six_month_reminder": String(enabled)]).withReadiness("too_early")
            let child = Child(id: "1", name: "Test", birthDate: today.minusMonths(months), profile: profile)
            return .resolve(kind: "six_month:1", childID: "1", productID: nil, active: child, recommendation: nil, today: today, due: [])
        }
        XCTAssertEqual(resolve(5, true), .home)
        XCTAssertEqual(resolve(6, false), .home)
        XCTAssertEqual(resolve(6, true), .readiness)
    }
}

extension ReadinessCheckTests {
    func testFirstEntryTapRespectsWindowAndCurrentProfile() {
        let now = today.atTime(LocalTime(11, 0))
        var input = ReminderInput(now: now, enabled: true, onboardedAt: now.plusHours(-24),
                                  childName: "Test", entries: [], marks: [:], productNames: [:])
        func destination() -> ReminderDestination {
            .resolve(kind: "FIRST_ENTRY", childID: "1", productID: nil, active: Child(id: "1", name: "Test"),
                     recommendation: nil, today: today, due: ReminderRules.due(input))
        }
        XCTAssertEqual(destination(), .newEntry)
        input.now = now.plusHours(-1)
        XCTAssertEqual(destination(), .home)
        input.now = today.atTime(LocalTime(20, 0))
        XCTAssertEqual(destination(), .home)
        input.now = now
        input.readyForNewFoods = false
        XCTAssertEqual(destination(), .home)
        input.readyForNewFoods = true
        input.onboardedAt = now.plusHours(-24 * 14)
        XCTAssertEqual(destination(), .home)
    }
}
