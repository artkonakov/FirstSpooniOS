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
                Text(L.s("assistant_tab_entry")).font(AppFont.bodyLarge).foregroundStyle(AppColors.inkMuted)
                Spacer()
            }.padding(.horizontal, 18).frame(minHeight: 54)
                .background(AppColors.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(AppColors.line, lineWidth: 1))
                .softShadow()
                .overlay {
                    if glowing && !reduceMotion {
                        AssistantGlow(phase: phase).opacity(opacity).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .task {
            guard !Self.played else { return }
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
        .background {
            let color = AppColors.background
            VStack(spacing: 0) {
                LinearGradient(stops: [
                    .init(color: color.opacity(0), location: 0),
                    .init(color: color.opacity(0.11), location: 0.3),
                    .init(color: color.opacity(0.36), location: 0.5),
                    .init(color: color.opacity(0.7), location: 0.7),
                    .init(color: color, location: 1)
                ], startPoint: .top, endPoint: .bottom).frame(height: 76)
                color
            }.padding(.top, -32).allowsHitTesting(false)
        }
    }
}

private struct AssistantGlow: View, Animatable {
    var phase: CGFloat
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let path = Path(roundedRect: rect, cornerRadius: rect.height / 2)
            let gradient = GraphicsContext.Shading.linearGradient(AppColors.assistantBorder,
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
            var halo = context
            halo.clip(to: path, options: .inverse)
            for i in 0..<10 {
                halo.opacity = Double(10 - i) * 0.009
                halo.stroke(path, with: gradient, lineWidth: CGFloat(4 + i * 2))
            }
            context.stroke(path, with: gradient, lineWidth: 2)
            if let point = path.trimmedPath(from: 0, to: max(phase, 0.0001)).currentPoint {
                context.stroke(path, with: .radialGradient(AppColors.assistantHighlight,
                    center: point, startRadius: 0, endRadius: size.height * 1.15), lineWidth: 2)
            }
        }
    }
}
