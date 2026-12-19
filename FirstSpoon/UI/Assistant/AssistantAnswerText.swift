import SwiftUI

extension AssistantReply {
    var validSources: [Source] {
        sources.filter {
            guard let url = URL(string: $0.url) else { return false }
            return url.scheme == "https" && url.host?.isEmpty == false
        }
    }

    var displayAnswer: String {
        answer.replacingOccurrences(
            of: #"(?i)\s*\((?:(?:источники?|sources?)\s*:\s*)?references/[a-z_]+(?:\s*,\s*references/[a-z_]+)*\)\s*$"#,
            with: "", options: .regularExpression)
    }
}

struct AssistantAnswerText: View {
    let reply: AssistantReply
    let open: (URL) -> Void
    @State private var choosing = false

    var body: some View {
        let sources = reply.validSources
        let target = URL(string: "firstspoon-sources://open")
        var answer = AttributedString(reply.displayAnswer)
        if !sources.isEmpty {
            var link = AttributedString(L.s(sources.count == 1 ? "assistant_source" : "assistant_sources"))
            link.link = target
            link.underlineStyle = .single
            answer += AttributedString(" · ") + link
        }
        return Text(answer).font(AppFont.bodyLarge)
            .foregroundStyle(reply.kind == "urgent" ? AppColors.alert : AppColors.ink)
            .textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { url in
                guard url == target else { return .discarded }
                if sources.count == 1, let url = URL(string: sources[0].url) { open(url) }
                else { choosing = true }
                return .handled
            })
            .confirmationDialog(L.s("assistant_sources"), isPresented: $choosing, titleVisibility: .visible) {
                ForEach(sources, id: \.self) { source in
                    Button(source.title) { if let url = URL(string: source.url) { open(url) } }
                }
                Button(L.s("close"), role: .cancel) {}
            }
    }
}
