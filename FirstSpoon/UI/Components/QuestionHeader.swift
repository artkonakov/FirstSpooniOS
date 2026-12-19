import SwiftUI

/// Для шагов без перехода по NavigationStack. Остальные получают шеврон через SystemBars.
struct StepBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(SystemBars.backIcon) }
            .tint(.primary)
            .accessibilityLabel(L.s("back"))
    }
}

struct QuestionHeader: View {
    let title: String
    let hint: String

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .appText(.titleLarge).foregroundStyle(AppColors.onPrimarySoft)
                .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 28)
                .frame(maxWidth: .infinity)
                .background {
                    QuestionBubble()
                        .fill(AppColors.primarySoft)
                        .stroke(AppColors.primarySoft, lineWidth: 1)
                        .stroke(AppColors.onPrimarySoft.opacity(0.21), lineWidth: 1)
                }
                .accessibilityAddTraits(.isHeader)
            if !hint.isEmpty {
                Text(hint).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted).padding(.horizontal, 16)
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
}

/// Общий контур, чтобы у основания хвостика не было горизонтальной черты.
private struct QuestionBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let body = RoundedRectangle(cornerRadius: AppRadius.large, style: .continuous)
            .path(in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(0, rect.height - 12)))
        let w = min(30, rect.width)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 0.5) * w, y: rect.maxY - 12 + y * 12)
        }
        var tail = Path()
        tail.move(to: point(0, -1 / 12))
        tail.addLine(to: point(0, 0))
        tail.addCurve(to: point(0.43, 0.82), control1: point(0.20, 0), control2: point(0.33, 0.50))
        tail.addQuadCurve(to: point(0.57, 0.82), control: point(0.50, 1.15))
        tail.addCurve(to: point(1, 0), control1: point(0.67, 0.50), control2: point(0.80, 0))
        tail.addLine(to: point(1, -1 / 12))
        tail.closeSubpath()
        return body.union(tail)
    }
}
