import SwiftUI
import FirstSpoonCore

struct FeedingHandoff: Identifiable {
    let id = UUID()
    let day: LocalDate
    let child: String
    let product: String
    let name: String

    @MainActor func valid(_ app: AppContainer) -> Bool {
        guard day == .today(), child == app.diary.activeChild?.id,
              let current = app.recommendations.result?.recommendation else { return false }
        switch current {
        case .tryNew, .continueSeries: return product == current.productId
        default: return false
        }
    }
}

extension AppContainer {
    func offerHandoff(after model: EntryViewModel) {
        let defaults = UserDefaults.standard
        let day = LocalDate.today()
        guard !defaults.bool(forKey: "handoff_shared"), defaults.integer(forKey: "handoff_declines") < 2,
              defaults.string(forKey: "handoff_day") != day.iso,
              model.amount == .refused || (model.reaction != .reaction && model.reaction != .unsure),
              let child = diary.activeChild, let id = recommendations.result?.recommendation.productId,
              model.productId != id, let product = catalog.catalog.productsById[id] else { return }
        let value = FeedingHandoff(day: day, child: child.id, product: id, name: product.name)
        if value.valid(self) { handoff = value }
    }
}

struct HandoffSheet: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss
    let offer: FeedingHandoff
    @State private var note = ""
    @State private var sharing = false
    @AppStorage("handoff_declines") private var declines = 0

    var body: some View {
        let sample = L.s("handoff_sample", offer.name.lowercased(with: UiLocale.locale))
        let message = [UiLocale.dayMonthYear(offer.day), sample, note.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    AppCard { Text(message).font(AppFont.bodyLarge) }
                    FieldLabel(L.s("handoff_note"))
                    AppTextField(text: $note, placeholder: L.s("handoff_note_placeholder"), multiline: true, minimumLines: 2)
                    AppButton(L.s("handoff_share")) {
                        guard offer.valid(app) else { dismiss(); return }
                        sharing = true
                    }
                    AppButton(L.s("handoff_later"), kind: .soft) {
                        declines += 1
                        Analytics.track(.feedingHandoff(action: "declined"))
                        dismiss()
                    }
                }.padding(screenPadding)
            }
            .appScreen().navigationTitle(L.s("handoff_title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(L.s("handoff_close")) { dismiss() } }
        }
        .onAppear {
            UserDefaults.standard.set(offer.day.iso, forKey: "handoff_day")
            Analytics.track(.feedingHandoff(action: "preview_opened"))
        }
        .onChange(of: app.diary.version) { if !offer.valid(app) { dismiss() } }
        .sheet(isPresented: $sharing, onDismiss: { dismiss() }) {
            ShareSheet(items: [message]).onAppear {
                UserDefaults.standard.set(true, forKey: "handoff_shared")
                Analytics.track(.feedingHandoff(action: "share_opened"))
            }
        }
    }
}
