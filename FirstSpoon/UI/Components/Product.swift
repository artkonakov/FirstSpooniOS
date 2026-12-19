import SwiftUI
import UIKit
import FirstSpoonCore

/// Картинка продукта в мягком квадрате; для своих продуктов (и без картинки) — первая буква названия.
struct ProductThumb: View {
    @Environment(AppContainer.self) private var app
    let productId: String
    let name: String
    var size: CGFloat = 56
    /// В календаре статистики фон рисует клетка — квадрат внутри не нужен.
    var background: Color? = AppColors.surfaceSoft

    var body: some View {
        ZStack {
            if let background {
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(background)
            }
            // Своё фото продукта (только у своих продуктов) — вместо буквы-заглушки.
            if let photo = app.photos.image(app.catalog.catalog.productsById[productId]?.photo) {
                Image(uiImage: photo).resizable().scaledToFill().frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
            } else if let image = ProductImages.image(productId) {
                Image(uiImage: image).resizable().scaledToFit().frame(width: size * 0.82, height: size * 0.82)
            } else {
                Text(name.prefix(1).uppercased()).font(AppFont.titleLarge).foregroundStyle(AppColors.inkMuted)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Компактная пилюля продукта со значком и названием — для списков на экране статистики.
/// Цвет задаётся вызывающим (фон и текст из `AppColors`), тап открывает страницу продукта.
struct ProductPill: View {
    let productId: String
    let name: String
    let background: Color
    let foreground: Color
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                ProductThumb(productId: productId, name: name, size: 28)
                Text(name).font(AppFont.labelMedium).foregroundStyle(foreground).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(background, in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

/// slug продукта → картинка из `Assets.xcassets/Products` (`product_<slug с _ вместо ->`, как в Android).
enum ProductImages {
    static func image(_ slug: String) -> UIImage? {
        UIImage(named: "product_" + slug.replacingOccurrences(of: "-", with: "_"))
    }
}

/// Пилюля с иконкой и текстом в цвете статуса.
struct Badge: View {
    let text: String
    let color: Color
    let background: Color
    var icon: String?
    var iconOnly = false
    @ScaledMetric(relativeTo: .subheadline) private var iconSize: CGFloat = 16

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(icon).resizable().scaledToFit().frame(width: iconSize, height: iconSize).accessibilityHidden(true)
            }
            if !iconOnly {
                Text(text).font(AppFont.labelMedium).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(color)
        .padding(5).padding(.trailing, iconOnly ? 0 : 5)
        .background(background, in: Capsule())
        .accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

struct StatusBadge: View {
    let status: ProductStatus
    let tries: Int
    var header = false
    var iconOnly = false

    var body: some View {
        switch status {
        case .notTried: EmptyView()
        case .inProgress:
            let label = L.s("series_of", tries, FeedingRules.seriesTarget)
            if header {
                Badge(text: label, color: AppColors.progress, background: AppColors.progressSoft, icon: "ic_clock_check_fill")
            } else {
                Text(label).font(AppFont.bodyMedium).foregroundStyle(AppColors.inkMuted)
            }
        case .introduced:
            Badge(text: L.s("status_introduced"), color: AppColors.good, background: AppColors.goodSoft,
                  icon: "ic_check_circle_fill", iconOnly: iconOnly)
        case .reaction where !header:
            HStack(spacing: 6) {
                Image("ic_warning_fill").resizable().frame(width: 16, height: 16).foregroundStyle(AppColors.alert)
                Text(L.s("status_reaction")).font(AppFont.bodyMedium).foregroundStyle(AppColors.inkMuted)
            }
        case .reaction, .allergy:
            Badge(text: L.s(status == .reaction ? "status_reaction" : "status_allergy"),
                  color: AppColors.alert, background: AppColors.alertSoft, icon: "ic_warning_fill")
        case .excluded:
            Badge(text: L.s("status_excluded"), color: AppColors.inkMuted, background: AppColors.neutralSoft, icon: "ic_ban")
        }
    }
}

/// Аллерген — свойство продукта. Аллергия — отметка конкретного ребёнка.
struct ProductFacts: View {
    let product: Product
    let progress: ProductProgress
    var header = false

    var body: some View {
        let warning = progress.status.needsAttention
        FlowLayout(spacing: 8, rowSpacing: 4) {
            if !header && warning {
                StatusBadge(status: progress.status, tries: progress.tries, header: true)
            }
            if header || (!product.isCustom && !warning) {
                Text(product.isCustom ? L.s("product_custom_note") : L.s("catalog_age", product.minAgeMonths))
                    .font(AppFont.bodyMedium).foregroundStyle(AppColors.inkMuted)
            }
            if header { StatusBadge(status: progress.status, tries: progress.tries, header: true) }
            if product.isAllergen {
                Badge(text: L.s("allergen_badge"), color: AppColors.progress, background: AppColors.progressSoft,
                      icon: "ic_allergen_shield_fill")
            }
            if !header && progress.status == .inProgress {
                StatusBadge(status: progress.status, tries: progress.tries)
            }
        }
    }
}

/// Строка продукта: превью, название, `supporting` под названием, `trailing` справа.
struct ProductRow<Supporting: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let productId: String
    let name: String
    var liked = false
    var diaryStyle = false
    @ViewBuilder var supporting: () -> Supporting
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            ProductThumb(productId: productId, name: name, size: typeSize.isAccessibilitySize ? 40 : diaryStyle ? 52 : 56)
                .overlay(alignment: .bottomTrailing) {
                    if liked {
                        Image("ic_heart_fill").resizable().scaledToFit().frame(width: 18, height: 18)
                            .foregroundStyle(AppColors.alert).padding(2).background(AppColors.surface, in: Circle())
                            .offset(x: 6, y: 6).accessibilityLabel(L.s("filter_favorites"))
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(AppFont.titleMedium).foregroundStyle(AppColors.ink).multilineTextAlignment(.leading)
                supporting()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 4) { trailing() }
        }
    }
}

/// Карточка продукта: строка продукта + `footer` под ней (например, «Записать 2-ю пробу»).
struct ProductCard<Supporting: View, Trailing: View, Footer: View>: View {
    let productId: String
    let name: String
    var onTap: (() -> Void)?
    var liked = false
    var diaryStyle = false
    @ViewBuilder var supporting: () -> Supporting
    @ViewBuilder var trailing: () -> Trailing
    var verticalInset: CGFloat = 16
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        AppCard(padding: EdgeInsets(top: verticalInset, leading: 16, bottom: verticalInset, trailing: 16), spacing: 10, onTap: onTap) {
            ProductRow(productId: productId, name: name, liked: liked, diaryStyle: diaryStyle, supporting: supporting, trailing: trailing)
            footer()
        }
    }
}

extension ProductCard where Trailing == EmptyView {
    init(productId: String, name: String, onTap: (() -> Void)? = nil,
         @ViewBuilder supporting: @escaping () -> Supporting,
         @ViewBuilder footer: @escaping () -> Footer) {
        self.init(productId: productId, name: name, onTap: onTap, supporting: supporting, trailing: { EmptyView() }, footer: footer)
    }
}

extension ProductCard where Trailing == EmptyView, Footer == EmptyView {
    init(productId: String, name: String, onTap: @escaping () -> Void, @ViewBuilder supporting: @escaping () -> Supporting) {
        self.init(productId: productId, name: name, onTap: onTap, supporting: supporting, trailing: { EmptyView() }, footer: { EmptyView() })
    }
}

extension ProductCard where Supporting == EmptyView, Trailing == EmptyView, Footer == EmptyView {
    init(productId: String, name: String, onTap: @escaping () -> Void) {
        self.init(productId: productId, name: name, onTap: onTap, supporting: { EmptyView() }, trailing: { EmptyView() }, footer: { EmptyView() })
    }
}

/// Аватар ребёнка: эмодзи по полу на мягком круге.
struct ChildAvatar: View {
    @Environment(AppContainer.self) private var app
    let child: Child
    var size: CGFloat = 56
    var body: some View {
        if let photo = app.photos.image(child.photo) {
            Image(uiImage: photo).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
        } else {
            ChildAvatarPlaceholder(sex: child.sex, size: size)
        }
    }
}

/// Аватар без фото: эмодзи по полу на мягком круге.
struct ChildAvatarPlaceholder: View {
    let sex: Sex?
    var size: CGFloat = 56
    var body: some View {
        SharedArt(name: sex.map { $0 == .male ? "onboarding_boy" : "onboarding_girl" } ?? "onboarding_baby")
            .padding(size * 0.09)
            .frame(width: size, height: size)
            .background(AppColors.primarySoft, in: Circle())
    }
}
