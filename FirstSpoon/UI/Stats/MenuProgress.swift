import SwiftUI
import FirstSpoonCore

struct MenuGroup: Identifiable {
    let id: String
    let name: String
    let image: String
    let color: Color
    let count: Int
    let total: Int
    let active: Bool

    static func make(_ catalog: Catalog, known: Set<String>, active: String? = nil, grouped: Bool) -> [Self] {
        let featured: [([String], String, String, Color)] = [
            (["vegetables"], "vegetables", "broccoli", Color(red: 0.57, green: 0.70, blue: 0.42)),
            (["fruits-berries"], "fruit", "apple", Color(red: 0.85, green: 0.58, blue: 0.51)),
            (["grains-cereals-sides"], "grains", "rice", Color(red: 0.85, green: 0.67, blue: 0.40)),
            (["meat-poultry","fish-seafood"], "meat_fish", "beef", Color(red: 0.77, green: 0.55, blue: 0.63)),
            (["dairy"], "dairy", "milk", Color(red: 0.64, green: 0.56, blue: 0.81))
        ]
        let byCategory = Dictionary(grouping: catalog.products, by: \.categoryId)
        let fixed = featured.flatMap { $0.0 }
        let ids = fixed + catalog.categories.map(\.id).filter { !fixed.contains($0) }
        let groups: [Self] = ids.compactMap { id in
            let spec = featured.first { $0.0.contains(id) }
            if grouped, let spec, id != spec.0.first { return nil }
            let items = (grouped ? spec?.0 ?? [id] : [id]).flatMap { byCategory[$0] ?? [] }
            guard let first = items.first, let category = catalog.categories.first(where: { $0.id == id }) else { return nil }
            return Self(id: id, name: grouped ? spec.map { L.s("home_menu_" + $0.1) } ?? category.name : category.name,
                        image: spec?.0.first == id ? spec?.2 ?? first.id : first.id, color: spec?.3 ?? AppColors.primary,
                        count: items.filter { known.contains($0.id) }.count, total: items.count, active: items.contains { $0.id == active })
        }
        guard grouped else { return groups }
        return groups.sorted {
            if ($0.count == $0.total) != ($1.count == $1.total) { return $0.count != $0.total }
            if $0.active != $1.active { return $0.active }
            return $0.count * $1.total > $1.count * $0.total
        }
    }
}

struct MenuProgress: View {
    let group: MenuGroup
    var compact = false
    var body: some View {
        if compact {
            HStack(spacing: 12) {
                ProductThumb(productId: group.image, name: group.name, size: 40)
                VStack(spacing: 6) {
                    HStack {
                        Text(group.name).font(AppFont.titleSmall)
                        Spacer()
                        count
                    }
                    bar
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    ProductThumb(productId: group.image, name: group.name, size: 40)
                    Spacer()
                    Chevron()
                }
                Text(group.name).font(AppFont.titleSmall).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                let label = L.s("home_menu_group_progress", group.count, group.total)
                (Text(String(group.count)).font(AppFont.titleLarge) +
                    Text(String(label.dropFirst(String(group.count).count))).font(AppFont.bodyMedium).foregroundColor(AppColors.inkMuted))
                bar
            }
        }
    }
    private var count: some View {
        Text(L.s("home_menu_group_progress", group.count, group.total)).font(AppFont.bodyMedium)
            .foregroundStyle(AppColors.inkMuted).fixedSize()
    }
    private var bar: some View {
        GeometryReader { geo in
            Capsule().fill(AppColors.surfaceSoft)
            Capsule().fill(group.color).frame(width: geo.size.width * CGFloat(group.count) / CGFloat(group.total))
        }.frame(height: compact ? 8 : 5)
    }
}

struct DashboardProgress: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav

    var body: some View {
        let progress = FeedingRules.progressByProduct(app.diary.entries, marks: app.diary.marks)
        let known = Set(progress.values.filter { $0.status == .introduced }.map(\.productId))
        let groups = MenuGroup.make(app.catalog.catalog, known: known, active: app.recommendations.result?.activeSeries, grouped: true)
        AppCard(onTap: { Analytics.track(.statsOpened); nav.open(.stats) }) {
            HStack {
                VStack(alignment: .leading) {
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(String(known.count)).font(AppFont.displaySmall)
                        Text(L.s("home_progress_of", FeedingRules.introductionGoal)).font(AppFont.titleMedium).foregroundStyle(AppColors.inkMuted)
                    }
                    Text(L.plural("home_menu_familiar", known.count)).font(AppFont.bodyMedium)
                }
                Spacer()
                Chevron()
            }
            GeometryReader { geo in
                Capsule().fill(AppColors.surfaceSoft)
                Capsule().fill(AppColors.primary)
                    .frame(width: geo.size.width * min(1, CGFloat(known.count) / CGFloat(FeedingRules.introductionGoal)))
            }.frame(height: 8)
            ForEach(groups.prefix(3)) { MenuProgress(group: $0, compact: true) }
            if groups.count > 3 {
                MenuProgress(group: groups[3], compact: true)
                    .mask(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom))
                    .accessibilityHidden(true)
                Text(L.plural("home_menu_more_categories", groups.count - 3, groups.count - 3))
                    .font(AppFont.labelLarge).foregroundStyle(AppColors.primary).frame(maxWidth: .infinity)
            }
        }
    }
}
