import SwiftUI
import FirstSpoonCore

struct Guide: Decodable, Identifiable {
    struct Part: Decodable { let title, body: String }
    struct Source: Decodable { let label, url: String }
    let id, title, lead, cover, cardTitle: String
    let sections: [Part]
    let sources: [Source]
    let emergency: Bool
    static let all: [Guide] = {
        guard let url = Bundle.main.url(forResource: "guides", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Guide].self, from: data)) ?? []
    }()
}

struct SharedArt: View {
    let name: String
    var body: some View {
        if let file = Bundle.main.path(forResource: name, ofType: "webp"), let image = UIImage(contentsOfFile: file) {
            Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true)
        }
    }
}

struct GuideDestination: View {
    @Environment(AppContainer.self) private var app
    let id: String
    var body: some View {
        if let guide = Guide.all.first(where: { $0.id == id }), guide.emergency || app.plus.entitled {
            GuideDetail(guide: guide)
        } else { GuidesView() }
    }
}

struct GuidesView: View {
    @Environment(AppContainer.self) private var app
    var body: some View {
        List(Guide.all.filter { $0.emergency || app.plus.visible }) { guide in
            let locked = !guide.emergency && !app.plus.entitled
            if locked {
                Button { app.plus.show("article") } label: {
                    row(guide)
                    Image(systemName: "lock")
                }
            } else {
                NavigationLink { GuideDestination(id: guide.id) } label: { row(guide) }
            }
        }.navigationTitle(L.s("guides_title"))
    }
    private func row(_ guide: Guide) -> some View {
        HStack {
            SharedArt(name: guide.cover).frame(width: 72)
            Text(L.s(guide.cardTitle)).foregroundStyle(AppColors.ink)
        }
    }
}

struct GuideDetail: View {
    @Environment(AppContainer.self) private var app
    @State private var read = false
    let guide: Guide
    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if !guide.emergency { SharedArt(name: guide.cover).frame(maxHeight: 220) }
                Text(L.s(guide.title)).font(.title.bold())
                if guide.emergency {
                    AppCard { Text(L.s(guide.lead)).font(AppFont.titleMedium).foregroundStyle(AppColors.alert) }
                } else { Text(L.s(guide.lead)) }
                if guide.id == "gagging", let choking = Guide.all.first(where: { $0.id == "choking" }) {
                    NavigationLink(L.s(choking.title)) { GuideDetail(guide: choking) }
                }
                if guide.emergency { SharedArt(name: guide.cover).frame(maxHeight: 180) }
                ForEach(guide.sections, id: \.body) { part in
                    if !part.title.isEmpty { Text(L.s(part.title)).font(.headline).id(part.title) }
                    Text(L.s(part.body))
                    if part.title == "guides_choking_protocol_title" {
                        ForEach(["infant", "older"], id: \.self) { age in
                            Button(L.s("guides_choking_" + age + "_link")) {
                                withAnimation { proxy.scrollTo("guides_choking_" + age + "_title", anchor: .top) }
                            }
                        }
                    }
                }
                Text(L.s("guides_sources")).font(.headline)
                ForEach(guide.sources, id: \.url) { source in
                    if let url = URL(string: source.url) { Link(L.s(source.label), destination: url) }
                }
                Color.clear.frame(height: 1).onAppear {
                    if !read { read = true; Analytics.track(.articleRead(article: guide.id)) }
                }
            }.font(AppFont.bodyLarge).padding(screenPadding)
        }
        }.appScreen().navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Analytics.track(.articleOpened(article: guide.id))
            if !guide.emergency { Analytics.track(.premiumFeatureUsed(feature: "article", access: app.plus.accessKind)) }
        }
    }
}

struct GuideStrip: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    var body: some View {
        HStack {
            SectionTitle(L.s("guides_title"))
            Spacer()
            Button(L.s("guides_all")) { nav.open(.guides) }.font(AppFont.labelLarge)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Guide.all.filter { $0.emergency || app.plus.visible }) { guide in
                    let locked = !guide.emergency && !app.plus.entitled
                    Button {
                        if locked { app.plus.show("article") } else { nav.open(.article(guide.id)) }
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            SharedArt(name: guide.cover).frame(width: 156, height: 110)
                                .overlay(alignment: .topTrailing) {
                                    if locked { Image(systemName: "lock.fill").padding(8).background(AppColors.primarySoft, in: Circle()) }
                                }
                            Text(L.s(guide.cardTitle)).font(AppFont.titleSmall).fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading).foregroundStyle(AppColors.ink)
                        }.frame(width: 156).padding(12).background(AppColors.surface, in: RoundedRectangle(cornerRadius: 22))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}
