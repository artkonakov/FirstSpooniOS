import SwiftUI
import FirstSpoonCore

/// Состояние экрана статистики — чистая функция дневника и каталога (порт Android `StatsViewModel`).
struct StatsState {
    let stats: FeedingStats.Stats
    private let products: [String: Product]

    @MainActor init(diary: DiaryRepository, catalog: Catalog, date: LocalDate = .today()) {
        stats = FeedingStats.build(entries: diary.entries, marks: diary.marks, today: date)
        products = catalog.productsById
    }

    func name(_ id: String) -> String { products[id]?.name ?? id }
}

/// Другой взгляд на дневник: сколько продуктов в меню, какие месяцы шли пробы и на что была реакция.
struct StatsView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav

    var body: some View {
        let today = LocalDate.today()
        let state = StatsState(diary: app.diary, catalog: app.catalog.catalog, date: today)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                let known = Set(state.stats.introduced)
                let entries = app.diary.entries.filter { $0.isTrial && $0.date <= today }
                let allergens = Set(known.flatMap { app.catalog.catalog.productsById[$0]?.allergenIds ?? [] })
                AppCard(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L.plural("stats_known_foods", known.count, known.count)).appText(.headlineMedium)
                        Text(L.plural("stats_already_familiar", known.count)).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted)
                    }
                    let fraction = min(CGFloat(known.count) / CGFloat(FeedingRules.introductionGoal), 1)
                    GeometryReader { geo in
                        Capsule().fill(AppColors.surfaceSoft)
                        Capsule().fill(AppColors.primary).frame(width: fraction * geo.size.width)
                    }.frame(height: 8)
                    .accessibilityElement()
                    .accessibilityLabel(L.s("stats_foods_title"))
                    .accessibilityValue("\(known.count) \(L.s("home_progress_of", FeedingRules.introductionGoal))")
                    let metrics = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                    metrics {
                        metric(entries.count, "stats_total_tries")
                        metric(entries.filter { $0.reaction == .unsure || $0.reaction == .reaction }.count, "stats_total_reactions")
                        metric(allergens.count, "stats_introduced_allergens")
                    }
                }
                CalendarCard(months: state.stats.months, name: { state.name($0) })
                SectionTitle(L.s("stats_foods_title"))
                categoryGrid(MenuGroup.make(app.catalog.catalog, known: known, grouped: false))

            }
            .padding(.horizontal, screenPadding)
            .padding(.bottom, 24)
        }
        .appScreen()
        .navigationTitle(L.s("stats_title"))
    }
    private func categoryGrid(_ groups: [MenuGroup]) -> some View {
        let columns = typeSize >= .xxLarge ? 1 : 2
        // Каждая пара — отдельная строка LazyVStack. Высоту выравниваем только внутри пары.
        return ForEach(Array(stride(from: 0, to: groups.count, by: columns)), id: \.self) { start in
            Grid(horizontalSpacing: 8) {
                GridRow {
                    ForEach(groups[start..<min(start + columns, groups.count)]) { group in
                        AppCard(padding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12),
                                onTap: { nav.open(.category(group.id)) }) { MenuProgress(group: group) }
                    }
                    if start + columns > groups.count { Color.clear.frame(height: 0) }
                }
            }
        }
    }

    private func metric(_ value: Int, _ key: String) -> some View {
        VStack(alignment: .leading) {
            Text(String(value)).appText(.headlineSmall)
            Text(L.s(key)).appText(.bodySmall).fixedSize(horizontal: false, vertical: true).foregroundStyle(AppColors.inkMuted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CalendarCard: View {
    let months: [FeedingStats.MonthGrid]
    let name: (String) -> String
    @State private var selected: String?

    private var month: FeedingStats.MonthGrid? {
        months.first { $0.key == selected } ?? months.first
    }

    var body: some View {
        AppCard(spacing: 0) {
            Text(L.s("stats_chart_title")).appText(.titleLarge)
            if months.allSatisfy({ $0.totalTries == 0 }) {
                Text(L.s("stats_chart_empty"))
                    .appText(.bodyLarge)
                    .foregroundStyle(AppColors.inkMuted)
                    .padding(.vertical, 48)
            } else if let month {
                monthChips
                monthGrid(month)
            }
        }
    }

    /// Горизонтальные чипы месяцев: активный — тёмный, остальные — белые с рамкой (как `AppChip`).
    private var monthChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(months, id: \.key) { m in
                    AppChip(label: monthName(m), selected: m.key == month?.key) { selected = m.key }
                }
            }
            .padding(.vertical, 2)
        }
        .padding(.top, 14)
    }

    @ViewBuilder
    private func monthGrid(_ month: FeedingStats.MonthGrid) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, day in
                    Text(day).appText(.labelSmall).dynamicTypeSize(...DynamicTypeSize.xxLarge).foregroundStyle(AppColors.inkFaint)
                        .frame(maxWidth: .infinity)
                }
            }
            let rows = stride(from: 0, to: month.cells.count, by: 7).map { start in
                Array(month.cells[start..<min(start + 7, month.cells.count)])
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 4) {
                    ForEach(row, id: \.date) { cell in dayCell(cell) }
                }
            }
        }
        .appText(.calendarNumber)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.top, 12)
        FlowLayout(spacing: 14, rowSpacing: 8) {
            LegendDot(color: AppColors.primary, label: L.s("stats_chart_legend_tries"))
            LegendDot(color: AppColors.alert, label: L.s("stats_chart_legend_reaction"))
            LegendDot(color: AppColors.surfaceSoft, label: L.s("stats_chart_legend_empty"))
        }
        .padding(.top, 14)
        Text("\(L.s("stats_tries_total", month.totalTries)) · \(L.s("stats_days_active", month.activeDays))")
            .appText(.bodyMedium)
            .foregroundStyle(AppColors.inkMuted)
            .padding(.top, 14)
    }

    private var weekdays: [String] {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = UiLocale.locale
        // `shortWeekdaySymbols` всегда начинается с воскресенья, какой бы ни был `firstWeekday`.
        let symbols = cal.shortWeekdaySymbols
        return symbols.count == 7 ? Array(symbols.dropFirst()) + [symbols[0]] : symbols
    }

    /// Название месяца для чипа: «Ноябрь» / «September» по языку приложения.
    /// `standaloneMonthSymbols` — именительный падеж (ноябрь), а не форматный («ноября» как в датах).
    private func monthName(_ m: FeedingStats.MonthGrid) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = UiLocale.locale
        let names = cal.standaloneMonthSymbols
        let name = names.indices.contains(m.month - 1) ? names[m.month - 1] : ""
        let label = UiLocale.language == .ru ? name.prefix(1).uppercased() + name.dropFirst() : name
        return months.first?.year == months.last?.year ? label : "\(label) \(m.year)"
    }

    @ViewBuilder
    private func dayCell(_ cell: FeedingStats.CalendarCell) -> some View {
        // Прямоугольники, а не квадраты: ширина по сетке 7, минимальная высота 40; номер даты чуть ниже верха.
        let reaction = cell.bar?.hasReaction == true
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        VStack(spacing: 0) {
            Text("\(cell.date.day)")
                .foregroundStyle(reaction ? AppColors.alert : AppColors.inkMuted)
                .padding(.top, 4)
            Spacer(minLength: 0)
            if let bar = cell.bar, let productId = bar.productIds.first {
                ZStack(alignment: .bottomTrailing) {
                    ProductThumb(productId: productId, name: name(productId), size: 24, background: nil)
                    if bar.tries > 1 {
                        Text("+\(bar.tries - 1)")
                            .foregroundStyle(AppColors.surface)
                            .padding(.horizontal, 3)
                            .background(AppColors.primary, in: Capsule())
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 40)
        .background(shape.fill(reaction ? AppColors.alertSoft : AppColors.surfaceSoft))
        .overlay {
            if reaction {
                shape.strokeBorder(AppColors.alert, lineWidth: 1.5)
            }
        }
        .opacity(cell.inMonth && !cell.isFuture ? 1 : 0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(UiLocale.dayMonth(cell.date))
        .accessibilityValue(cell.bar.map { bar in
            [bar.productIds.first.map(name), L.s("stats_tries_total", bar.tries),
             bar.hasReaction ? L.s("stats_chart_legend_reaction") : nil].compactMap { $0 }.joined(separator: ", ")
        } ?? (cell.inMonth && !cell.isFuture ? L.s("stats_chart_legend_empty") : ""))
    }
}

private struct LegendDot: View {
    let color: Color
    let label: String
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).overlay(Circle().strokeBorder(AppColors.line, lineWidth: color == AppColors.surfaceSoft ? 1 : 0)).frame(width: 10, height: 10)
            Text(label).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted).fixedSize(horizontal: false, vertical: true)
        }
    }
}
