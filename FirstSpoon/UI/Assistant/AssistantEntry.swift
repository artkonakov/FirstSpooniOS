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
    @Environment(Navigator.self) private var nav
    var body: some View {
        Button {
            Analytics.track(.assistantOpened(source: .home))
            nav.open(.assistant(productId: nil))
        } label: {
            HStack(spacing: 12) {
                Image("ic_sparkles").resizable().scaledToFit().frame(width: 24, height: 24).foregroundStyle(AppColors.primary)
                Text(L.s("assistant_tab_entry")).font(AppFont.bodyLarge).foregroundStyle(AppColors.inkMuted)
                Spacer()
            }.padding(.horizontal, 18).frame(minHeight: 54)
                .background(AppColors.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(AppColors.line, lineWidth: 1))
                .softShadow()
        }
        .buttonStyle(.plain)
        .padding(.horizontal, screenPadding).padding(.vertical, 8)
    }
}
