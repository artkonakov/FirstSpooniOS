import SwiftUI
import FirstSpoonCore

extension Labels {
    static func illustration(_ reaction: Reaction) -> String {
        switch reaction {
        case .unknown: "ic_entry_waiting"
        case .none: "ic_entry_neutral"
        case .good: "ic_entry_good"
        case .unsure: "ic_entry_unsure"
        case .reaction: "ic_entry_bad"
        }
    }

    static func illustration(_ meal: Meal) -> String {
        switch meal {
        case .breakfast: "ic_entry_sunrise"
        case .lunch: "ic_entry_sun"
        case .dinner: "ic_entry_moon"
        case .snack: "ic_entry_apple"
        }
    }
}

struct ReactionArt: View {
    let value: Reaction
    var body: some View {
        if value != .unknown && value != .none {
            Image(Labels.illustration(value)).resizable().scaledToFit().frame(width: 36, height: 36)
                .accessibilityLabel(Labels.label(value))
        }
    }
}

struct ReactionChoices<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    @ViewBuilder var content: (Reaction) -> Content
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            ForEach(Labels.reactionChoices, id: \.self) { reaction in content(reaction) }
        }.fixedSize(horizontal: false, vertical: true)
    }
}
