import SwiftUI
import FirstSpoonCore

struct Guide: Decodable, Identifiable {
    struct Part: Decodable, Identifiable {
        let title, body: String
        var id: String { title.isEmpty ? body : title }
    }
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

/// Только неизменяемые иллюстрации из бандла. UIImage(named:) повторно использует
/// уже загруженные изображения и освобождает их при нехватке памяти.
private func bundledArt(_ name: String) -> UIImage? {
    UIImage(named: name + ".webp")
}

struct SharedArt: View {
    let name: String
    var body: some View {
        if let image = bundledArt(name) {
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

private extension Guide {
    static let featuredIDs = ["choking", "rash", "readiness", "first-spoon", "refusal", "milk", "textures", "allergens"]

    static func visible(plus: Bool) -> [Guide] {
        all.filter { $0.emergency || plus }
    }

    @MainActor func open(in app: AppContainer, nav: Navigator) {
        if emergency || app.plus.entitled { nav.open(.article(id)) }
        else { app.plus.show("article") }
    }
}

private struct GuideCover: View {
    let guide: Guide

    var body: some View {
        Color.clear.overlay {
            if let image = bundledArt(guide.cover) {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }.clipped().accessibilityHidden(true)
    }
}

private struct GuidePlus: View {
    var compact = false

    var body: some View {
        Badge(text: L.s("plus_badge"), color: AppColors.primary, background: AppColors.primarySoft,
              icon: "ic_sparkles", iconOnly: compact)
    }
}

struct GuidesView: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(Guide.visible(plus: app.plus.visible)) { guide in
                    AppCard(padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16),
                            onTap: { guide.open(in: app, nav: nav) }) {
                        HStack(spacing: 14) {
                            GuideCover(guide: guide).frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            Text(L.s(guide.title)).appText(.titleMedium).foregroundStyle(AppColors.ink)
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            HStack(spacing: 8) {
                                if !guide.emergency { GuidePlus(compact: true) }
                                Chevron().accessibilityHidden(true)
                            }
                        }
                    }
                }
            }.padding(.horizontal, screenPadding).padding(.vertical, 12)
        }
        .appScreen().navigationTitle(L.s("guides_all")).navigationBarTitleDisplayMode(.inline)
    }
}

struct GuideStrip: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let visible = Guide.visible(plus: app.plus.visible)
        let featured = app.plus.visible ? Guide.featuredIDs.compactMap { id in visible.first { $0.id == id } } : visible
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: L.s("guides_title")) {
                Button(L.s("guides_see_all")) { nav.open(.guides) }.appText(.labelLarge)
                    .frame(minWidth: 44, minHeight: 44).accessibilityLabel(L.s("guides_all"))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(featured) { guide in
                        tile(guide) { guide.open(in: app, nav: nav) }
                    }
                    tile(nil) { nav.open(.guides) }
                }.padding(.horizontal, screenPadding)
            }
            .padding(.horizontal, -screenPadding)
        }
    }

    private func tile(_ guide: Guide?, action: @escaping () -> Void) -> some View {
        let width: CGFloat = typeSize >= .xxxLarge ? 224 : 164
        return Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if let guide {
                        GuideCover(guide: guide)
                    } else {
                        AppColors.primary.opacity(0.1).overlay {
                            Image("ic_chevron_right").foregroundStyle(AppColors.primary)
                        }
                    }
                }
                .frame(width: width, height: width / 1.5)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if let guide, !guide.emergency { GuidePlus().padding(8) }
                }
                Text(L.s(guide?.cardTitle ?? "guides_all")).appText(.labelMedium)
                    .multilineTextAlignment(.leading).foregroundStyle(AppColors.ink)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10).padding(.bottom, 10)
            }.frame(width: width, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
        }.buttonStyle(PressableStyle())
    }
}

struct GuideDetail: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    @State private var opened = false
    @State private var read = false
    @State private var introHeight: CGFloat = 0
    @State private var collapsed = false
    @State private var source: Guide.Source?
    let guide: Guide

    var body: some View {
        GeometryReader { geo in
            let top = max(0, geo.frame(in: .global).minY)
            let bottom = geo.frame(in: .global).maxY
            let preferred = min(geo.size.width / 1.5, (geo.size.height + top) * 0.38)
            let available = geo.size.height + top - introHeight - 36
            let height = guide.emergency ? max(top, min(preferred, available)) : preferred
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        GuideCover(guide: guide).frame(height: height).padding(.top, -top)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(L.s(guide.title.replacingOccurrences(of: "_title", with: "_cover")))
                            .accessibilityHidden(guide.emergency)
                        VStack(alignment: .leading, spacing: 24) {
                            VStack(alignment: .leading, spacing: guide.emergency ? 16 : 4) {
                                Text(L.s(guide.title)).appText(.headlineMedium)
                                    .accessibilityAddTraits(.isHeader)
                                    .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < top } action: { collapsed = $0 }
                                if guide.emergency {
                                    AppCard(padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)) {
                                        Text(L.s(guide.lead)).appText(.titleMedium).foregroundStyle(AppColors.alert)
                                    }
                                } else {
                                    Text(L.s(guide.lead))
                                }
                            }.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { introHeight = $0 }
                            if guide.id == "gagging" {
                                TextLink(L.s("guides_choking_title")) { nav.open(.article("choking")) }
                            }
                            ForEach(guide.sections) { part in
                                VStack(alignment: .leading, spacing: 6) {
                                    if !part.title.isEmpty {
                                        Text(L.s(part.title)).appText(.titleLarge).accessibilityAddTraits(.isHeader)
                                    }
                                    Text(L.s(part.body))
                                    if part.title == "guides_choking_protocol_title" {
                                        FlowLayout(spacing: 6) {
                                            TextLink(L.s("guides_choking_infant_link")) {
                                                proxy.scrollTo("guides_choking_infant_title", anchor: .top)
                                            }
                                            TextLink(L.s("guides_choking_older_link")) {
                                                proxy.scrollTo("guides_choking_older_title", anchor: .top)
                                            }
                                        }
                                    }
                                }.id(part.id)
                            }
                            sources
                            Color.clear.frame(height: 1)
                                .onGeometryChange(for: Bool.self) { point in
                                    point.frame(in: .global).minY <= bottom
                                } action: { visible in
                                    if visible && !read { read = true; Analytics.track(.articleRead(article: guide.id)) }
                                }
                        }.padding(.horizontal, screenPadding)
                    }.appText(.bodyLarge).foregroundStyle(AppColors.ink)
                }
            }
        }
        .appScreen().navigationBarTitleDisplayMode(.inline)
        .navigationTitle(collapsed ? L.s(guide.title) : "")
        .sheet(item: $source) { item in
            if let url = URL(string: item.url) { SafariView(url: url).ignoresSafeArea() }
        }
        .onAppear {
            guard !opened else { return }
            opened = true
            Analytics.track(.articleOpened(article: guide.id))
            if !guide.emergency { app.plus.trackUse("article") }
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            Text(L.s("guides_sources")).appText(.titleMedium).padding(.top, 20).accessibilityAddTraits(.isHeader)
            Text(L.s("guides_reviewed")).foregroundStyle(AppColors.inkMuted).padding(.vertical, 4)
            ForEach(guide.sources) { item in
                Button { source = item } label: {
                    Text(L.s(item.label)).underline().foregroundStyle(AppColors.inkMuted)
                        .multilineTextAlignment(.leading).padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.appText(.bodySmall)
    }
}

extension Guide.Source: Identifiable {
    var id: String { url }
}
