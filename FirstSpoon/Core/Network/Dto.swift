import FirstSpoonCore
import Foundation

// DTO сервера (auth-function, API.md). Ключи — snake_case, кодировщики ApiClient конвертируют сами.

struct AuthEmailRequest: Encodable { let email: String }

struct VerifyRequest: Encodable {
    let email: String
    let code: String
    /// Вход с анонимного аккаунта: его подписки сервер перенесёт в аккаунт, в который входим.
    let anonymousRefreshToken: String?
}

struct ChangeEmailRequest: Encodable { let newEmail: String }
struct CodeRequest: Encodable { let code: String }
struct RefreshRequest: Encodable { let refreshToken: String }

struct StatusResponse: Decodable { let status: String? }

/// `/auth/email`: либо `{status: code_sent, otp_required: true}`, либо сразу токены (`otp_required: false`).
struct AuthEmailResponse: Decodable {
    let status: String?
    let otpRequired: Bool?
    let token: String?
    let refreshToken: String?
    let userId: String?
    let email: String?
}

struct TokenResponse: Decodable {
    let token: String
    let refreshToken: String
    let userId: String
    /// nil — анонимный пользователь (`/auth/anonymous`).
    let email: String?
}

/// Ответ `/auth/email/change/verify`: новый access token; refresh token прежний.
struct EmailChangedResponse: Decodable {
    let token: String
    let userId: String
    let email: String
}

struct UserMeResponse: Codable {
    let subscription: Subscription?
    let subscriptions: [Subscription]?
    let testPlusUntil: String?
    let userId: String
    let email: String?
}

struct DeleteAccountResponse: Decodable { let status: String? }

extension UserMeResponse {
    struct Subscription: Codable {
        let status: String
        let active: Bool?
        let inTrial: Bool?
        let expiresAt: String?
        let productCode: String?
        let sandbox: Bool?
        let store: String?
    }

    var access: Entitlement {
        func parse(_ raw: String) -> Date? {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions.insert(.withFractionalSeconds)
            return formatter.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
        }
        var records = (subscriptions ?? subscription.map { [$0] } ?? []).compactMap { sub -> StoreSubscription? in
            guard sub.status == "active", sub.active != false, sub.sandbox != true else { return nil }
            let end = sub.expiresAt.flatMap(parse)
            guard sub.expiresAt == nil || end != nil else { return nil }
            return StoreSubscription(productId: sub.productCode ?? "account", expiresAt: end, source: sub.store ?? "account")
        }
        if let end = testPlusUntil.flatMap(parse) {
            records.append(StoreSubscription(productId: "test", expiresAt: end, source: "admin_test"))
        }
        return Entitlement(server: records)
    }
}
