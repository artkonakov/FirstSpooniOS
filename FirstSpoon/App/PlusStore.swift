import SwiftUI
import FirstSpoonCore

@MainActor @Observable
final class PlusStore {
    private var access = Entitlement()
    private var now = Date()
    private var expiry: Task<Void, Never>?
    var presented = false
    private(set) var source = "profile"
    func trackUse(_ feature: String) {
        guard visible, let kind = access.analyticsAccess(at: Date()) else { return }
        Analytics.track(.premiumFeatureUsed(feature: feature, access: kind))
    }
    private var hasTest = false
    func show(_ origin: String) {
        guard visible && !entitled else { return }
        source = origin
        if origin != "home" && origin != "profile" && origin != "assistant" { Analytics.track(.premiumFeatureLocked(feature: origin)) }
        presented = true
    }
    /// Пока на iOS нет оплаты, шторка входа доступна только по явному действию.
    var onboardingSkipReason: AnalyticsEvent.PaywallSkip {
        guard entitled else { return .unavailable }
        return access.analyticsAccess(at: Date()) == "test" ? .test : .active
    }

    var visible: Bool { PaidAccess.allowed() }
    var entitled: Bool { visible && access.isActive(max(now, Date())) }

    func apply(_ profile: UserMeResponse?, restored: Bool = false) {
        expiry?.cancel()
        let wasTest = hasTest
        access = profile?.access ?? Entitlement()
        let test = access.server.contains { $0.source == "admin_test" && $0.isActive(Date()) }
        hasTest = test
        if visible && !restored && test && !wasTest { Analytics.track(.testPlusStarted) }
        if visible && !test && wasTest && profile != nil { Analytics.track(.testPlusExpired) }
        now = Date()
        if entitled { presented = false }
        let ends = access.server.compactMap { item in
            item.expiresAt?.addingTimeInterval(item.source == "admin_test" ? 0 : Plus.offlineGrace)
        }
        if let end = ends.max(), end > now {
            expiry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow + 0.1))
                if !Task.isCancelled { self?.now = Date() }
            }
        }
    }
}

struct PlusSheet: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var login: AuthViewModel?
    @State private var code: AuthViewModel?
    @State private var tracked = false
    @State private var checking = false
    @State private var message = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    SharedArt(name: "onboarding_meals").frame(height: 92)
                    Text(L.s("paywall_title")).appText(.headlineMedium)
                    Text(L.s("plus_web_description")).appText(.bodyLarge)
                    AppButton(L.s("plus_web_soon"), enabled: false) {}
                    if app.auth.isAnonymous {
                        AppButton(L.s("plus_web_login"), kind: .soft) {
                            let model = AuthViewModel(auth: app.auth, mode: .login)
                            model.onSuccess = { dismiss() }
                            login = model
                        }
                    } else {
                        AppButton(L.s("plus_web_check"), kind: .soft, loading: checking) {
                            checking = true
                            Task {
                                let ok = await app.auth.refreshProfile()
                                checking = false
                                message = L.s(ok ? "plus_web_missing" : "error_generic")
                            }
                        }
                    }
                    if !message.isEmpty { Text(message) }
                }.multilineTextAlignment(.center).padding(screenPadding)
            }
            .appScreen()
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button(action: { dismiss() }) { Image("ic_close").accessibilityLabel(L.s("close")) }
            } }
            .navigationDestination(item: $login) { model in
                AuthEmailView(model: model, onCodeSent: { code = $0 })
            }
            .navigationDestination(item: $code) { AuthCodeView(model: $0) }
        }
        .onChange(of: app.session.state) { _, state in
            if case .loggedIn(.some) = state, login != nil { dismiss() }
        }
        .presentationDetents([.fraction(0.65), .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            if !tracked {
                Analytics.track(.paywallOpened(source: app.plus.source))
                tracked = true
            }
        }
        .onDisappear {
            if tracked && !app.plus.entitled { Analytics.track(.paywallClosed(source: app.plus.source)) }
        }
    }
}
