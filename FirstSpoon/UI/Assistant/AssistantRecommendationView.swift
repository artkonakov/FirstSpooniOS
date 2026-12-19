import SwiftUI
import FirstSpoonCore

extension AssistantReply {
    var followUps: [String] {
        guard kind == "answer" || kind == "medical" else { return [] }
        var values: [String] = []
        for suggestion in (suggestions ?? []).prefix(2) {
            let text = suggestion.drop { $0.isWhitespace || $0 == "?" || $0 == "¿" }
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, text.utf16.count <= 1000, !values.contains(text) { values.append(text) }
        }
        return values
    }
}

struct AssistantSnapshot: Codable {
    let day: LocalDate
    let current: Recommendation
    let tomorrow: Recommendation?
}

struct AssistantTrial: Hashable {
    let turn: String
    let child: String
    let owner: String
    let product: String
    let day: LocalDate

    @MainActor func matches(_ app: AppContainer) -> Bool {
        guard day == .today(), app.diary.activeChild?.id == child, app.tokens.userId == owner,
              let rec = app.recommendations.result?.recommendation, AssistantPilot.enabled else { return false }
        switch rec {
        case .tryNew, .continueSeries: return rec.productId == product
        default: return false
        }
    }
}

struct AssistantRecommendationView: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    let turn: AssistantTurn
    let snapshot: AssistantSnapshot
    let child: String
    let owner: String
    let latest: Bool
    let waiting: Bool
    let blocked: Bool
    let refresh: () -> Void

    var body: some View {
        RecommendationCard(rec: snapshot.current, catalog: app.catalog.catalog,
                           onOpenProduct: { nav.open(.product($0)) }, onOther: { _ in }, snapshot: snapshot)
        if let id = turn.entryID {
            if app.diary.entries.contains(where: { $0.id == id }) {
                Text(L.s("assistant_trial_saved")).appText(.bodyMedium)
                Button(L.s("assistant_open_trial")) { nav.open(.entry(entryId: id, productId: nil)) }.appText(.labelLarge)
            } else { Text(L.s("assistant_trial_deleted")).appText(.bodyMedium) }
        } else if latest, let id = snapshot.current.productId {
            let trial = AssistantTrial(turn: turn.id, child: child, owner: owner, product: id, day: snapshot.day)
            switch snapshot.current {
            case .tryNew, .continueSeries:
                if trial.matches(app) {
                    AppButton(L.s("product_record_try"), enabled: !waiting) { nav.open(.assistantTrial(trial)) }
                } else if !blocked && app.recommendations.result != nil {
                    Button(L.s("assistant_refresh_recommendation"), action: refresh).disabled(waiting).appText(.labelLarge)
                }
            default: EmptyView()
            }
        }
    }
}
