import SwiftUI
import SafariServices
import FirstSpoonCore

/// Граф входа: приветствие → [email → код].
struct AuthFlow: View {
    @Environment(AppContainer.self) private var app
    @State private var path: [AuthRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView(onContinue: { app.auth.startAnonymous() }, onLogin: { path.append(.email(.login)) })
                .onAppear { Analytics.track(.welcomeShown) }
                .navigationDestination(for: AuthRoute.self) { route in
                    switch route {
                    case .email(let mode): AuthEmailView(model: AuthViewModel(auth: app.auth, mode: mode), onCodeSent: { path.append(.code($0)) })
                    case .code(let model): AuthCodeView(model: model)
                    }
                }
        }
    }
}

enum AuthRoute: Hashable {
    case email(AuthMode)
    case code(AuthViewModel)
}

/// Первый экран до входа: название, «Продолжить», «У меня уже есть аккаунт», ссылки на документы.
struct WelcomeView: View {
    let onContinue: () -> Void
    let onLogin: () -> Void
    @State private var document: URL?

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .appScreen()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $document) { SafariView(url: $0).ignoresSafeArea() }
    }

    private var content: some View {
        VStack(spacing: 0) {
            Text(L.s("welcome_app_name")).font(AppFont.titleLarge).foregroundStyle(AppColors.ink)
            Spacer()
            Image("first_foods_bowl").resizable().scaledToFit().frame(maxWidth: 264, maxHeight: 205)
                .accessibilityHidden(true)
            Text(L.s("welcome_intro_title")).font(AppFont.headlineSmall).foregroundStyle(AppColors.ink)
                .multilineTextAlignment(.center).padding(.top, 20).frame(maxWidth: 360)
            Spacer()
            VStack(spacing: 16) {
                AppButton(L.s("welcome_continue"), action: onContinue)
                AppButton(L.s("welcome_have_account"), kind: .ghost, action: onLogin)
                legal
            }
        }
        .padding(.horizontal, screenPadding)
        .padding(.vertical, 16)
    }

    /// «Продолжая, вы принимаете условия использования и политику конфиденциальности» — ссылки открываются внутри приложения.
    private var legal: some View {
        var text = AttributedString(L.s("welcome_legal_prefix") + " ")
        text.foregroundColor = AppColors.inkMuted
        var terms = AttributedString(L.s("welcome_legal_terms"))
        terms.link = URL(string: L.s("url_terms"))
        var and = AttributedString(" " + L.s("welcome_legal_and") + " ")
        and.foregroundColor = AppColors.inkMuted
        var privacy = AttributedString(L.s("welcome_legal_privacy"))
        privacy.link = URL(string: L.s("url_privacy"))
        terms.underlineStyle = .single
        privacy.underlineStyle = .single
        return Text(text + terms + and + privacy)
            .font(AppFont.bodyMedium)
            .tint(AppColors.primary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
            .environment(\.openURL, OpenURLAction { url in
                document = url
                return .handled
            })
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

/// Документы открываем внутри приложения (аналог Custom Tabs).
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    var closeStyle: SFSafariViewController.DismissButtonStyle = .done
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let browser = SFSafariViewController(url: url)
        browser.dismissButtonStyle = closeStyle
        return browser
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
