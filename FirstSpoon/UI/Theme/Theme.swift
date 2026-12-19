import SwiftUI
import UIKit
import CoreText

/*
 * Тема «крупно и мягко» (как в Android `ui/theme/Theme.kt`): шрифт Onest, крупная типографика, большие скругления,
 * белые карточки на тёплом фоне. Цвета статусов — только для текста и бейджей, карточки всегда белые.
 */

extension Color {
    /// Цвет, меняющийся со светлой/тёмной темой.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Палитра приложения. В экранах — только отсюда, `Color(...)` с литералами в экранах не писать.
enum AppColors {
    static let assistantBorder = Gradient(colors: [0x9372FF, 0xE88DE3, 0x8172FF, 0x53CFEA].map { Color(UIColor(hex: $0)) })
    static let assistantHighlight = Gradient(stops: [
        .init(color: Color(UIColor(hex: 0xFAFFFF)), location: 0),
        .init(color: Color(UIColor(hex: 0x72E5FF)), location: 0.35),
        .init(color: Color(UIColor(hex: 0x7651FF)), location: 0.72),
        .init(color: Color(UIColor(hex: 0x7651FF)).opacity(0), location: 1)
    ])
    static let primary = Color(light: 0x5B3FD1, dark: 0xB7A6FF)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x241466)
    static let background = Color(light: 0xF7F4EF, dark: 0x141217)
    static let surface = Color(light: 0xFFFFFF, dark: 0x221F26)

    static let ink = Color(light: 0x1F1B24, dark: 0xF2EEF6)
    static let inkMuted = Color(light: 0x5E5866, dark: 0xB9B2C2)
    static let inkFaint = Color(light: 0x9A93A3, dark: 0x857E8E)
    static let surfaceSoft = Color(light: 0xF0ECE6, dark: 0x2E2A33)
    static let line = Color(light: 0xE7E1D9, dark: 0x3A3540)
    static let primarySoft = Color(light: 0xECE7FF, dark: 0x332A5C)
    static let onPrimarySoft = Color(light: 0x5B3FD1, dark: 0xDCD3FF)
    static let good = Color(light: 0x2F8F5B, dark: 0x7FD3A1)
    static let goodSoft = Color(light: 0xE3F4E8, dark: 0x1F3A2A)
    static let progress = Color(light: 0xC2621B, dark: 0xF2A66B)
    static let progressSoft = Color(light: 0xFDEBDD, dark: 0x3F2A1A)
    static let alert = Color(light: 0xC2364B, dark: 0xF08A9A)
    static let alertSoft = Color(light: 0xFCE4E7, dark: 0x45222A)
    static let neutralSoft = Color(light: 0xEEEAE4, dark: 0x2E2A33)
}

/// Скругления (как `AppShapes` в Android).
enum AppRadius {
    static let small: CGFloat = 18   // превью продукта
    static let medium: CGFloat = 20  // поля, плитки выбора
    static let large: CGFloat = 28   // карточки
}

/// Горизонтальный отступ экранов.
let screenPadding: CGFloat = 20

/// Типографика Onest (вариативный шрифт: вес задаём осью `wght`).
enum AppFont {
    static func uiFont(_ size: CGFloat, _ weight: CGFloat) -> UIFont {
        registerOnce
        let wght = 0x77676874 // 'wght'
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "Onest-Regular",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wght: weight],
        ])
        return UIFont(descriptor: descriptor, size: size)
    }

    private static let registerOnce: Void = {
        if let url = Bundle.main.url(forResource: "Onest", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()
}

/// Размер, высота строки, вес Onest и трекинг в em из Android ui/theme/Theme.kt.
struct AppTextStyle {
    let size: CGFloat
    let line: CGFloat
    let weight: CGFloat
    let tracking: CGFloat

    private init(_ size: CGFloat, _ line: CGFloat, _ weight: CGFloat, _ tracking: CGFloat = 0) {
        self.size = size
        self.line = line
        self.weight = weight
        self.tracking = tracking
    }

    static let displaySmall = Self(40, 43, 700, -0.02)
    static let headlineMedium = Self(32, 36, 700, -0.02)
    static let headlineSmall = Self(26, 30, 700, -0.01)
    static let titleLarge = Self(20, 23, 700)
    static let titleMedium = Self(18, 23, 600)
    static let titleSmall = Self(16, 19, 600)
    static let bodyLarge = Self(18, 24, 400)
    static let bodyMedium = Self(16, 20, 400)
    static let bodySmall = Self(14, 18, 400)
    static let labelLarge = Self(16, 20, 600)
    static let labelMedium = Self(14, 18, 600)
    static let labelSmall = Self(12, 15, 600)
    static let caption = Self(12, 15, 400)
    static let calendarNumber = Self(10, 12, 600)

    var font: UIFont { AppFont.uiFont(size, weight) }

    var relativeTo: Font.TextStyle {
        switch size {
        case 32...: return .largeTitle
        case 24...: return .title2
        case 20...: return .title3
        case 16...: return .body
        case 14...: return .subheadline
        default: return .caption
        }
    }
}

private struct AppTextModifier: ViewModifier {
    let style: AppTextStyle
    @ScaledMetric private var size: CGFloat

    init(_ style: AppTextStyle) {
        self.style = style
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        let font = AppFont.uiFont(size, style.weight)
        let line = size * style.line / style.size
        let text = content.font(Font(font)).tracking(size * style.tracking)
        if #available(iOS 26, *) {
            text.lineHeight(.exact(points: line))
        } else {
            // До iOS 26 SwiftUI позволяет только добавить интервал к высоте шрифта.
            text.lineSpacing(max(0, line - font.lineHeight))
        }
    }
}

extension View {
    func appText(_ style: AppTextStyle) -> some View {
        modifier(AppTextModifier(style))
    }
}

extension View {
    /// Мягкая тень карточек: почти незаметная, только чтобы белое отделялось от тёплого фона.
    func softShadow(radius: CGFloat = 10) -> some View {
        shadow(color: .black.opacity(0.035), radius: radius / 2, x: 0, y: radius / 4)
    }
}

/// Системные панели (навбар, таб-бар) остаются нативными; задаём только шрифт Onest и цвета бренда.
enum SystemBars {
    static let backIcon = "ic_chevron_left"

    static func configure() {
        let ink = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xF2EEF6) : UIColor(hex: 0x1F1B24) }
        let large: [NSAttributedString.Key: Any] = [.font: AppTextStyle.displaySmall.font, .foregroundColor: ink]
        let inline: [NSAttributedString.Key: Any] = [.font: AppTextStyle.titleLarge.font, .foregroundColor: ink]

        let tab = UITabBarItem.appearance()
        for state: UIControl.State in [.normal, .selected] {
            tab.setTitleTextAttributes([.font: AppTextStyle.labelSmall.font], for: state)
        }

        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        standard.largeTitleTextAttributes = large
        standard.titleTextAttributes = inline
        let edge = UINavigationBarAppearance()
        edge.configureWithTransparentBackground()
        edge.largeTitleTextAttributes = large
        edge.titleTextAttributes = inline
        let back = UIImage(named: backIcon)?.withRenderingMode(.alwaysTemplate)
        for appearance in [standard, edge] {
            appearance.setBackIndicatorImage(back, transitionMaskImage: back)
        }
        let bar = UINavigationBar.appearance()
        bar.standardAppearance = standard
        bar.compactAppearance = standard
        bar.scrollEdgeAppearance = edge
        bar.compactScrollEdgeAppearance = edge
    }
}
