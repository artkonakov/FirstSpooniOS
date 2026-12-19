import SwiftUI

struct QuestionHeader: View {
    let title: String
    let hint: String

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(AppFont.titleMedium).foregroundStyle(AppColors.primary)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                .background(AppColors.primarySoft, in: RoundedRectangle(cornerRadius: 24))
                .overlay(alignment: .bottom) {
                    Path { p in
                        p.move(to: .zero)
                        p.addCurve(to: CGPoint(x: 15, y: 12), control1: CGPoint(x: 9, y: 0), control2: CGPoint(x: 11, y: 12))
                        p.addCurve(to: CGPoint(x: 30, y: 0), control1: CGPoint(x: 19, y: 12), control2: CGPoint(x: 21, y: 0))
                    }.fill(AppColors.primarySoft).frame(width: 30, height: 12).offset(y: 11)
                }
                .padding(.bottom, 10).accessibilityAddTraits(.isHeader)
            if !hint.isEmpty {
                Text(hint).font(AppFont.bodyMedium).foregroundStyle(AppColors.inkMuted).padding(.horizontal, 16)
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
}
