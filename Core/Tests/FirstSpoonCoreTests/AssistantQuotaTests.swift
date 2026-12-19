import XCTest
@testable import FirstSpoonCore

final class AssistantQuotaTests: XCTestCase {
    func testRejectionSurvivesUnchangedQuotaUntilUpgrade() {
        var state = AssistantQuotaState()
        let free = AssistantQuota(tier: "free", remainingTokens: 10, resetAt: nil)
        state.refresh(free)
        state.reject(remaining: 10, resetAt: nil)
        state.refresh(free)
        XCTAssertTrue(state.blocked)
        state.refresh(AssistantQuota(tier: "paid", remainingTokens: 10, resetAt: nil))
        XCTAssertFalse(state.blocked)
    }

    func testResetDateAndRefill() throws {
        var state = AssistantQuotaState()
        let quota = AssistantQuota(tier: "paid", remainingTokens: 5, resetAt: "2026-10-12T10:00:00.000Z")
        let reset = try XCTUnwrap(quota.resetDate)
        state.refresh(quota)
        state.reject(remaining: 5, resetAt: nil)
        state.refresh(quota, now: reset.addingTimeInterval(-1))
        XCTAssertTrue(state.blocked)
        state.refresh(quota, now: reset)
        XCTAssertFalse(state.blocked)
        state.refresh(AssistantQuota(tier: "paid", remainingTokens: 0, resetAt: nil))
        XCTAssertTrue(state.blocked)
        state.reject(remaining: 0, resetAt: nil)
        state.refresh(quota)
        XCTAssertFalse(state.blocked)
    }
}
