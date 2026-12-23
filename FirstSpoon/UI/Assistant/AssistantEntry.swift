import SwiftUI
import FirstSpoonCore

extension View {
    func withAssistant() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if AssistantPilot.enabled { AssistantEntry() }
        }
    }
}

private struct AssistantEntry: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.mainVisible) private var mainVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Общий флаг для всех вкладок до завершения процесса.
    @MainActor private static var played = false
    @State private var glowing = false
    @State private var phase: CGFloat = 0
    @State private var opacity: Double = 1
    var body: some View {
        Button {
            app.assistant = AssistantPresentation(source: .home)
        } label: {
            HStack(spacing: 12) {
                Image("ic_sparkles").resizable().scaledToFit().frame(width: 24, height: 24).foregroundStyle(AppColors.primary)
                Text(L.s("assistant_tab_entry")).appText(.bodyLarge).foregroundStyle(AppColors.inkMuted)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.horizontal, 18).frame(minHeight: 54)
                .background(AppColors.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(AppColors.line, lineWidth: 1))
                .softShadow()
        }
        .buttonStyle(.plain)
        .overlay {
            if glowing && !reduceMotion {
                AssistantGlow(phase: phase)
                    .opacity(opacity).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .task(id: mainVisible) {
            guard mainVisible, !Self.played else { return }
            Self.played = true
            guard !reduceMotion else { return }
            glowing = true
            defer { glowing = false }
            withAnimation(.linear(duration: 4.2)) { phase = 1 }
            do { try await Task.sleep(for: .milliseconds(4200)) } catch { return }
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.9)) { opacity = 0 }
            try? await Task.sleep(for: .milliseconds(900))
        }
        .padding(.horizontal, screenPadding).padding(.vertical, 8)
    }
}

private struct AssistantGlow: View, Animatable {
    // Половина самой широкой линии ореола плюс запас для сглаживания.
    private let bleed: CGFloat = 12
    var phase: CGFloat
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let field = CGRect(origin: .zero, size: size).insetBy(dx: bleed, dy: bleed)
            let rect = field.insetBy(dx: 1, dy: 1)
            let path = Path(roundedRect: rect, cornerRadius: rect.height / 2)
            let gradient = GraphicsContext.Shading.linearGradient(AppColors.assistantBorder,
                startPoint: field.origin, endPoint: CGPoint(x: field.maxX, y: field.minY))
            var halo = context
            halo.clip(to: path, options: .inverse)
            for i in 0..<10 {
                halo.opacity = Double(10 - i) * 0.009
                halo.stroke(path, with: gradient, lineWidth: CGFloat(4 + i * 2))
            }
            context.stroke(path, with: gradient, lineWidth: 2)
            if let point = path.trimmedPath(from: 0, to: max(phase, 0.0001)).currentPoint {
                context.stroke(path, with: .radialGradient(AppColors.assistantHighlight,
                    center: point, startRadius: 0, endRadius: field.height * 1.15), lineWidth: 2)
            }
        }.padding(-bleed)
    }
}
