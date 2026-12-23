import SwiftUI
import FirstSpoonCore

/// Страница продукта: описание, статус, пробы, отметки и избранное для активного ребёнка.
struct ProductView: View {
    @ScaledMetric(relativeTo: .body) private var tileWidth: CGFloat = 340
    @State private var availableWidth: CGFloat = 0
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    let productId: String
    @State private var confirmDelete = false
    @State private var deleteFailed = false

    private static let marks: [(ProductMark, String, String)] = [
        (.known, "mark_known", "ic_check_circle_fill"), (.allergy, "mark_allergy", "ic_warning_fill"), (.excluded, "mark_excluded", "ic_ban"),
    ]

    var body: some View {
        let catalog = app.catalog.catalog
        let own = app.diary.entries.filter { $0.productId == productId }
        let mark = app.diary.marks[productId]
        let progress = FeedingRules.progressOf(productId, own, mark: mark)
        let liked = app.diary.favorites.contains(productId)
        ScrollView {
            if let product = catalog.productsById[productId] {
                content(product, catalog: catalog, own: own, mark: mark, progress: progress)
                    .padding(.horizontal, screenPadding)
                    .padding(.vertical, 12)
                    .task(id: product.id) {
                        Analytics.track(.productOpened(food: product.isCustom ? .custom : .catalog(product.id)))
                    }
            }
        }
        .bottomAction {
            if catalog.productsById[productId] != nil {
                let nextDay = progress.status == .inProgress && !own.contains { $0.date == .today() }
                AppButton(nextDay ? L.s("home_record_try", progress.tries + 1) : L.s("product_record_try"), icon: "ic_add_square_fill") {
                    nav.open(.entry(entryId: nil, productId: productId, source: "product"))
                }
                .padding(.horizontal, screenPadding)
                .padding(.vertical, 12)
            }
        }
        .appScreen()
        .navigationTitle(catalog.productsById[productId]?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Свой продукт можно изменить (название, категория, аллергены, фото).
            if catalog.productsById[productId]?.isCustom == true {
                ToolbarItem(placement: .primaryAction) {
                    Button { nav.open(.editCustomProduct(productId)) } label: { Image("ic_edit") }
                        .accessibilityLabel(L.s("custom_edit"))
                }
            }
            if catalog.productsById[productId] != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button { try? app.diary.setLiked(productId, !liked) } label: {
                        Image(liked ? "ic_heart_fill" : "ic_heart").foregroundStyle(liked ? AppColors.alert : AppColors.primary)
                    }
                    .accessibilityLabel(L.s(liked ? "product_unlike" : "product_like"))
                }
            }
        }
        .alert(L.s("product_delete_custom_confirm", catalog.productsById[productId]?.name ?? ""), isPresented: $confirmDelete) {
            Button(L.s("delete"), role: .destructive) {
                guard canDelete(catalog) else { return }
                do {
                    try app.catalog.deleteCustomProduct(productId)
                    nav.back()
                } catch { deleteFailed = true }
            }
            Button(L.s("cancel"), role: .cancel) {}
        }
        .alert(L.s("storage_delete_error"), isPresented: $deleteFailed) {
            Button(L.s("ok"), role: .cancel) {}
        }
    }

    /// Свой продукт без проб (ни у одного ребёнка) можно удалить.
    private func canDelete(_ catalog: Catalog) -> Bool {
        catalog.productsById[productId]?.isCustom == true && !app.diary.hasEntries(productId)
    }

    @ViewBuilder
    private func content(_ product: Product, catalog: Catalog, own: [DiaryEntry], mark: ProductMark?, progress: ProductProgress) -> some View {
        let child = app.diary.activeChild
        // Названия аллергенов, на которые у ребёнка аллергия; в середине фразы — со строчной («аллергия: яйцо»).
        let childAllergies = product.allergenIds
            .filter { child?.profile.knownAllergens.contains($0) == true }
            .compactMap { id in catalog.allergens.first { $0.id == id }?.name.lowercased(with: UiLocale.locale) }
        LazyVStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 18) {
                ProductThumb(productId: product.id, name: product.name, size: 72)
                VStack(alignment: .leading, spacing: 10) {
                    Text(product.name).appText(.headlineSmall).foregroundStyle(AppColors.ink)
                    ProductFacts(product: product, progress: progress, header: true)
                }
            }
            if !childAllergies.isEmpty {
                AppCard {
                    HStack(alignment: .top, spacing: 12) {
                        Image("ic_warning_fill").foregroundStyle(AppColors.alert)
                        Text(L.s("product_allergy_warning",
                                 childName(child?.name ?? "", sex: child?.sex, case: .genitive, fallback: "child_name_fallback_gen"),
                                 childAllergies.joined(separator: ", ")))
                            .appText(.bodyLarge).foregroundStyle(AppColors.alert)
                    }
                }
            }
            if !product.description.isEmpty { InfoCard(title: L.s("product_about"), text: product.description) }
            if product.isAllergen {
                InfoCard(title: L.s(product.allergens.count == 1 ? "allergen_badge" : "custom_allergens"),
                         text: product.allergens.joined(separator: ", "))
            }
            if !product.firstServing.isEmpty { InfoCard(title: L.s("product_first_serving"), text: product.firstServing) }

            if AssistantPilot.enabled {
                AppButton(L.s("assistant_serving"), kind: .soft) {
                    app.assistant = AssistantPresentation(source: .product, productId: product.id)
                    }
            }

            SectionTitle(L.s("product_marks"))
            Text(L.s("product_marks_hint")).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted)
            let useRows = availableWidth < tileWidth
            let markLayout = useRows ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            markLayout {
                ForEach(Self.marks, id: \.0) { m, label, icon in
                    // Повторный тап по той же отметке снимает её.
                    let color = m == .known ? AppColors.good : m == .allergy ? AppColors.alert : AppColors.inkMuted
                    let toggle = { _ = try? app.diary.setMark(productId, mark == m ? nil : m) }
                    if useRows {
                        ChoiceRow(label: L.s(label), selected: mark == m, icon: icon, iconColor: color, action: toggle)
                    } else {
                        ChoiceTile(label: L.s(label), selected: mark == m, icon: icon + "_32", iconColor: color, action: toggle)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }

            SectionTitle(L.s("product_tries"))
            if own.isEmpty {
                Text(L.s("product_no_tries")).appText(.bodyLarge).foregroundStyle(AppColors.inkMuted)
            } else {
                ForEach(own) { entry in TryRow(entry: entry) { nav.open(.entry(entryId: entry.id, productId: nil)) } }
            }
            if canDelete(catalog) {
                AppButton(L.s("product_delete_custom"), kind: .danger) { confirmDelete = true }.padding(.top, 12)
            }
        }
    }
}

private struct InfoCard: View {
    let title: String
    let text: String
    var body: some View {
        AppCard(spacing: 8) {
            FieldLabel(title, inset: 0)
            Text(text).appText(.bodyLarge).foregroundStyle(AppColors.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Одна проба: дата и время, количество, реакция эмодзи. Тап — редактирование.
private struct TryRow: View {
    let entry: DiaryEntry
    let onTap: () -> Void
    var body: some View {
        let meta = [entry.time.map(UiLocale.time), entry.amount.map(Labels.label)].compactMap { $0 }
        AppCard(padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16), onTap: onTap) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Labels.dayTitle(entry.date, withYear: false)).appText(.titleMedium).foregroundStyle(AppColors.ink)
                    EntryMetadata(text: meta.joined(separator: " · "), photos: entry.photos)
                }
                Spacer()
                if entry.isTrial { ReactionArt(value: entry.reaction) }
                Chevron()
            }
        }
    }
}
