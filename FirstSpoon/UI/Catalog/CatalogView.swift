import SwiftUI
import FirstSpoonCore

enum CatalogFilter: String, CaseIterable {
    case all, favorites, notTried = "not_tried", inProgress = "in_progress", introduced, attention

    var label: String {
        switch self {
        case .all: return L.s("filter_all")
        case .favorites: return L.s("filter_favorites")
        case .notTried: return L.s("filter_not_tried")
        case .inProgress: return L.s("filter_in_progress")
        case .introduced: return L.s("filter_introduced")
        case .attention: return L.s("filter_attention")
        }
    }

    func matches(_ row: CatalogRow) -> Bool {
        switch self {
        case .all: return true
        case .favorites: return row.liked
        case .notTried: return row.progress.status == .notTried
        case .inProgress: return row.progress.status == .inProgress
        case .introduced: return row.introduced
        case .attention: return row.progress.status.needsAttention
        }
    }
}

struct CatalogRow: Identifiable {
    var id: String { product.id }
    let product: Product
    let progress: ProductProgress
    let liked: Bool
    let markedKnown: Bool

    var introduced: Bool {
        progress.status == .introduced ||
            (progress.status == .reaction && (markedKnown || progress.tries >= FeedingRules.seriesTarget))
    }
}

/// Поиск и фильтр вкладки — переживают переключение вкладок.
@Observable final class CatalogViewState {
    var categoryID: String?
    var query = ""
    var filter = CatalogFilter.all
}

/// Каталог. Вкладка «Продукты»: тап открывает страницу продукта. Режим выбора для пробы (`pickMode`): тап возвращает продукт.
struct CatalogView: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    @Bindable var state: CatalogViewState
    @ScaledMetric(relativeTo: .body) private var minimumTextWidth: CGFloat = 212
    @State private var narrow = false
    var pickMode = false
    var onBack: (() -> Void)?
    let onPick: (String) -> Void

    var body: some View {
        let sections = makeSections()
        ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(CatalogFilter.allCases, id: \.self) { f in
                                AppChip(label: f.label, selected: state.filter == f) { state.filter = f }
                            }
                        }
                        .padding(.horizontal, screenPadding)
                        .padding(.vertical, 2)
                    }
                    if sections.isEmpty {
                        EmptyState(illustration: "onboarding_browse", title: L.s("catalog_empty_title"), text: L.s("catalog_empty"))
                        AppButton(L.s("custom_add"), kind: .soft, icon: "ic_plus") { addCustom() }
                            .padding(.horizontal, screenPadding).padding(.top, 12)
                    }
                    ForEach(sections, id: \.0.id) { category, rows in
                        if state.categoryID == nil { SectionTitle(category.name).padding(.horizontal, screenPadding) }
                        ForEach(rows) { row in
                            CatalogItem(row: row, narrow: narrow) { onPick(row.product.id) }.padding(.horizontal, screenPadding)
                        }
                    }
                }
                .padding(.bottom, 32)
        }
        // У всех строк одна ширина. Учитываем отступы экрана, карточки, картинку, интервалы и шеврон.
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.size.width - 2 * screenPadding - 32 - 56 - 32 - 28 < minimumTextWidth
        } action: { narrow = $0 }
        .onChange(of: state.filter) { Analytics.track(.catalogFilterUsed(filter: state.filter.rawValue)) }
        .task(id: state.query) {
            guard !state.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            Analytics.track(.catalogSearch)
            if makeSections().isEmpty { Analytics.track(.catalogSearchEmpty) }
        }
        .scrollDismissesKeyboard(.immediately)
        .appScreen()
        .navigationTitle(app.catalog.catalog.categories.first { $0.id == state.categoryID }?.name ?? L.s(pickMode ? "entry_product_pick" : "products_title"))
        .searchable(text: $state.query, placement: .navigationBarDrawer(displayMode: .always), prompt: L.s("catalog_search"))
        .toolbar {
            if let onBack {
                ToolbarItem(placement: .cancellationAction) { Button(L.s("cancel"), action: onBack) }
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: addCustom) { Image("ic_plus") }.accessibilityLabel(L.s("custom_add"))
            }
        }
    }

    private func addCustom() { nav.open(.customProduct(query: state.query)) }

    private func makeSections() -> [(FirstSpoonCore.Category, [CatalogRow])] {
        let catalog = app.catalog.catalog
        let progress = app.diary.progressByProduct
        let needle = state.query.trimmingCharacters(in: .whitespaces).lowercased()
        let favorites = app.diary.favorites
        let marks = app.diary.marks
        let filter = state.filter
        let rows = catalog.products
            .map { CatalogRow(product: $0, progress: progress[$0.id] ?? ProductProgress(productId: $0.id, tries: 0, status: .notTried),
                              liked: favorites.contains($0.id),
                              markedKnown: marks[$0.id] == .known) }
            .filter { (needle.isEmpty || $0.product.name.lowercased().contains(needle)) && filter.matches($0) }
        let byCategory = Dictionary(grouping: rows, by: { (r: CatalogRow) in r.product.categoryId })
        return catalog.categories.filter { state.categoryID == nil || state.categoryID == $0.id }.compactMap { c in byCategory[c.id].map { (c, $0) } }
    }
}

private struct CatalogItem: View {
    let row: CatalogRow
    let narrow: Bool
    let onTap: () -> Void

    var body: some View {
        let p = row.product
        let excluded = row.progress.status == .excluded
        ProductCard(productId: p.id, name: p.name, onTap: onTap, liked: row.liked) {
            ProductFacts(product: p, progress: row.progress)
        } trailing: {
            if row.introduced {
                StatusBadge(status: .introduced, tries: row.progress.tries, iconOnly: narrow).fixedSize()
            } else if excluded && !narrow {
                StatusBadge(status: .excluded, tries: row.progress.tries).fixedSize()
            }
            Chevron().accessibilityHidden(true)
        } footer: {
            if excluded && narrow {
                StatusBadge(status: .excluded, tries: row.progress.tries).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}
