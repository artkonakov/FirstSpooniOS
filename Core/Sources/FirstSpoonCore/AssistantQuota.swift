import Foundation

public struct AssistantQuota: Decodable, Sendable {
    public let tier: String
    public let remainingTokens: Int
    public let resetAt: String?
    public var resetDate: Date? { Self.parse(resetAt) }

    fileprivate static func parse(_ value: String?) -> Date? {
        guard let value else { return nil }
        let format = ISO8601DateFormatter()
        if let date = format.date(from: value) { return date }
        format.formatOptions.insert(.withFractionalSeconds)
        return format.date(from: value)
    }
}

/// Сервер может отклонить вопрос и при положительном остатке токенов.
public struct AssistantQuotaState: Sendable {
    public private(set) var quota: AssistantQuota?
    private struct Rejection: Sendable {
        let tier: String?
        let remaining: Int?
        let resetAt: String?
    }
    private var rejection: Rejection?
    public init() {}
    public var blocked: Bool { rejection != nil || quota?.remainingTokens == 0 }
    public var resetDate: Date? { AssistantQuota.parse(rejection?.resetAt ?? quota?.resetAt) }

    public mutating func reject(remaining: Int?, resetAt: String?) {
        rejection = Rejection(tier: quota?.tier, remaining: remaining, resetAt: resetAt ?? quota?.resetAt)
    }

    public mutating func refresh(_ next: AssistantQuota, now: Date = Date()) {
        if let previous = rejection,
           (previous.resetAt != nil && previous.resetAt != next.resetAt) ||
           (previous.tier != nil && previous.tier != next.tier) ||
           (previous.remaining.map { next.remainingTokens > $0 } == true) ||
           (AssistantQuota.parse(previous.resetAt).map { $0 <= now } == true) {
            rejection = nil
        }
        quota = next
    }
}
