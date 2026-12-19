import SwiftUI
import FirstSpoonCore

/// Все пробы активного ребёнка по дням, свежие сверху.
struct DiaryView: View {
    @State private var choosingProduct = false
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav

    var body: some View {
        let records = DiaryTimelineItem.newestFirst(entries: app.diary.entries, meals: app.diary.recipeMeals)
        var days: [(LocalDate, [DiaryTimelineItem])] = []
        for record in records {
            if days.last?.0 == record.date { days[days.count - 1].1.append(record) }
            else { days.append((record.date, [record])) }
        }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if days.isEmpty {
                    EmptyState(illustration: "empty_diary", title: L.s("home_empty_title"), text: L.s("diary_empty"))
                    AppButton(L.s("diary_choose_product"), size: .medium, fill: false) { choosingProduct = true }
                        .frame(maxWidth: .infinity)
                }
                ForEach(days, id: \.0) { day in
                    SectionTitle(Labels.dayTitle(day.0))
                    ForEach(day.1) { record in
                        switch record {
                        case .product(let entry):
                            EntryCard(entry: entry, name: name(entry.productId)) {
                                nav.open(.entry(entryId: entry.id, productId: nil))
                            }
                        case .meal(let meal):
                            RecipeMealCard(meal: meal) {
                                nav.open(.recipeMeal(recipeId: nil, childId: nil, entryId: meal.id))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, screenPadding)
            .padding(.bottom, 24)
        }
        .appScreen()
        .navigationTitle(L.s("diary_title"))
        .sheet(isPresented: $choosingProduct) {
            ProductPicker { id in
                choosingProduct = false
                nav.open(.entry(entryId: nil, productId: id, source: "diary"))
            } onClose: { choosingProduct = false }
        }
    }

    private func name(_ id: String) -> String { app.catalog.catalog.productsById[id]?.name ?? id }
}

private struct EntryCard: View {
    @Environment(AppContainer.self) private var app
    let entry: DiaryEntry
    let name: String
    let onTap: () -> Void
    var body: some View {
        let meta = [entry.time.map(UiLocale.time), entry.amount == .refused ? L.s("amount_refused") : nil].compactMap { $0 }.joined(separator: " · ")
        ProductCard(productId: entry.productId, name: name, onTap: onTap,
                    supporting: {
                        if !meta.isEmpty { Text(meta).font(AppFont.bodyMedium).foregroundStyle(AppColors.inkMuted) }
                        EntryPhotoBadge(store: app.photos, photos: entry.photos)
                    },
                    trailing: { if entry.isTrial && entry.reaction != .unknown { ReactionArt(value: entry.reaction) }; Chevron() },
                    footer: { EmptyView() })
    }
}
