import Foundation
import XCTest
@testable import FirstSpoonCore

/// Долгий аудит. Без FAMILY_AUDIT_DIR не меняет дерево проекта.
final class FamilyAuditTests: XCTestCase {
    struct Summary: Encodable {
        let id: Int
        let name: String
        var trials = 0, refused = 0, reactions = 0, introduced = 0, pauseDays = 0
        var noChoiceDays = 0, sameDayProducts = 0, reminderConflicts = 0, longestRepeat = 0
    }

    private let names = [
        "Ровно полгода", "Первые пробы в девять месяцев", "Полгода через месяц", "Готовность подтвердят через две недели",
        "Знакомы пять продуктов", "Уже пробовали двадцать продуктов", "Экзема в профиле", "Аллергия в семье",
        "Яйцо отмечено в профиле", "Аллерген уточнили после пробы", "Редкие записи", "Две недели перерыва",
        "Записи по выходным", "Каждая вторая попытка с отказом", "Семь отказов подряд", "Только отказы",
        "Сомнения раз в десять дней", "Реакции в случайные дни", "Реакция отмечена позже", "Снята ошибочная оценка",
        "Начаты сразу два продукта", "Дважды подряд из очереди", "Три записи за утро", "Две записи за день и ещё одна завтра",
        "Историю дополняют задним числом", "Удаление последней записи", "Знакомый продукт каждый день", "Всё исключено",
        "Выбор из альтернатив", "Любимые продукты и пропуски"
    ]
    private let config = Strategies.config(Strategies.byId(Strategies.classic))
    private let start = LocalDate(2027, 11, 17) // Включает Новый год и 29 февраля.
    private let base = ["zucchini", "broccoli", "carrot", "pumpkin", "cauliflower"]
    private var trace = "family,date,morning,product,action,evening,trialCount,introduced,earlyProducts,reminderToday\n"

    func testSixMonths() throws {
        XCTAssertEqual(names.count, 30)
        let rows = names.enumerated().map { simulate($0.offset + 1, $0.element) }
        XCTAssertEqual(trace.split(separator: "\n").count, 5401)
        if let folder = ProcessInfo.processInfo.environment["FAMILY_AUDIT_DIR"] {
            let url = URL(fileURLWithPath: folder, isDirectory: true)
            let json = JSONEncoder()
            json.outputFormatting = [.prettyPrinted, .sortedKeys]
            try json.encode(rows).write(to: url.appendingPathComponent("families.json"))
            try trace.write(to: url.appendingPathComponent("families-days.csv"), atomically: true, encoding: .utf8)
        }
    }

    func testCatalogueBoundary() {
        let marks = Dictionary(uniqueKeysWithValues: RecTestKit.catalog.map { ($0.id, ProductMark.known) })
        let ctx = RecTestKit.ctx(ageMonths: 24, marks: marks, today: RecTestKit.today)
        XCTAssertEqual(RecommendationEngine.recommend(ctx, config: config).recommendation.kindName, "Nothing")
        let known = FeedingStats.build(entries: [], marks: marks, today: ctx.today).introduced.count
        XCTAssertEqual(known, marks.count)
        print("All catalogue items known: \(known) / \(FeedingRules.introductionGoal), no remaining suggestions")
    }

    private func simulate(_ n: Int, _ name: String) -> Summary {
        var row = Summary(id: n, name: name)
        var rng = SeededRandom(UInt64(20261223 + n))
        var answers = ["head_control": "yes", "sits_with_support": n == 4 ? "no" : "yes"]
        if n == 7 { answers["eczema"] = "yes" }
        if n == 8 { answers["family_allergy"] = "yes" }
        if n == 9 { answers["known_allergens"] = "egg" }
        let birth = start.minusMonths([2: 9, 3: 5, 6: 10, 10: 9][n] ?? 6)
        var marks: [String: ProductMark] = [:]
        if [5, 10, 27].contains(n) { for id in base { marks[id] = .known } }
        if n == 6 { for p in RecTestKit.catalog.prefix(20) { marks[p.id] = .known } }
        if n == 28 { for p in RecTestKit.catalog { marks[p.id] = .excluded } }
        var entries: [DiaryEntry] = []
        var previous = "", streak = 0, serial = 0
        var early = Set<String>()
        func add(_ id: String, _ date: LocalDate, _ reaction: Reaction = .good, refused: Bool = false) {
            serial += 1
            let time = LocalTime(8, entries.prefix { $0.date == date }.count * 15)
            entries.insert(DiaryEntry(id: String(serial), productId: id, date: date, time: time,
                                      amount: refused ? .refused : .little, reaction: refused ? .unknown : reaction), at: 0)
        }
        if n == 10 { add("egg-yolk", start.minusDays(1)) }
        if n == 21 || n == 22 {
            add("broccoli", start.minusDays(5))
            add("broccoli", start.minusDays(4))
            add("zucchini", start.minusDays(1))
        }
        for d in 0..<180 {
            let today = start.plusDays(d)
            let label = "family \(n), \(today.iso)"
            if n == 4 && d == 14 { answers["sits_with_support"] = "yes" }
            if n == 10 && d == 0 { answers["known_allergens"] = "egg" }
            if n == 19 && d == 2 { entries[0].reaction = .reaction }
            if n == 20 && d == 1 { entries[0].reaction = .good }
            if n == 25 && d == 5 { add("pear", today.minusDays(1)) }
            if n == 26 && d % 9 == 1 { entries.removeFirst() }
            let child = Child(id: String(n), name: name, birthDate: birth, profile: ChildProfile(answers))
            func recommend(_ skip: Set<String> = []) -> RecommendationResult {
                let ctx = RecommendationContext(today: today, child: child, products: RecTestKit.catalog,
                    entries: entries, marks: marks, favorites: n == 30 ? ["apple", "pear"] : [], skipped: skip)
                return RecommendationEngine.recommend(ctx, config: config)
            }
            if n == 27 { add("carrot", today) }
            let original = recommend()
            var morning = original
            if n == 29, original.ranking.count > 1, let first = original.recommendation.productId {
                morning = recommend([first])
                XCTAssertNotEqual(morning.recommendation.productId, first, label)
            }
            let rec = morning.recommendation
            let pid = rec.productId ?? ""
            let before = entries.filter { $0.amount != .refused }
            let previousById = Dictionary(grouping: before, by: \.productId)
            let currentKnown = Set(previousById.keys).union(marks.keys).filter { id in
                let history = previousById[id] ?? []
                return marks[id] != .allergy && marks[id] != .excluded && !history.contains(where: { $0.hasReaction })
                    && (marks[id] == .known || Set(history.map(\.date)).count >= 3)
            }
            let lastBad = before.filter { $0.reaction == .unsure || $0.reaction == .reaction }.map(\.date).max()
            let mustPause = lastBad.map { $0.plusDays(3) > today } ?? false
            XCTAssertEqual(rec.kindName == "Wait", mustPause, label)
            XCTAssertEqual(rec.kindName == "NotReady", (n == 3 && today < birth.plusMonths(6)) || (n == 4 && d < 14), label)
            XCTAssertEqual(Set(morning.queued).count, morning.queued.count, label)
            if let active = morning.activeSeries { XCTAssertFalse(morning.queued.contains(active), label) }
            if n == 22 && d == 1 { XCTAssertEqual(pid, "zucchini", label) }
            if n == 21 && d == 0 { XCTAssertEqual(pid, "broccoli", label) }
            let skip = (n == 11 && rng.next() % 3 != 0) || (n == 12 && (1...14).contains(d))
                || (n == 13 && today.weekdayMondayBased < 5) || (n == 30 && rng.next() % 4 == 0)
            var action = "-"
            switch rec {
            case .wait(let until, _, _):
                XCTAssertEqual(until, lastBad?.plusDays(3), label)
                row.pauseDays += 1
            case .nothing:
                row.noChoiceDays += 1
            case .notReady: break
            case .done: XCTFail(label)
            case .continueSeries, .tryNew:
                guard let p = RecTestKit.byId[pid] else { XCTFail(label); return row }
                XCTAssertNil(marks[pid], label)
                XCTAssertFalse(p.containsKnownAllergen(child.profile.knownAllergens), label)
                XCTAssertLessThanOrEqual(p.minAgeMonths, child.ageMonths(today)!, label)
                let prior = before.filter { $0.productId == pid }
                XCTAssertFalse(prior.contains(where: { $0.hasReaction }), label)
                if case .tryNew = rec {
                    XCTAssertTrue(prior.isEmpty, label)
                    XCTAssertNil(morning.activeSeries, label)
                    XCTAssertTrue(morning.queued.isEmpty, label)
                    if !p.allergenIds.isEmpty {
                        XCTAssertGreaterThanOrEqual(currentKnown.count, 5, label)
                        XCTAssertFalse([7, 8].contains(n), label)
                        let starts = Dictionary(grouping: before.filter { RecTestKit.byId[$0.productId]?.isAllergen == true }, by: \.productId)
                        for group in starts.values { XCTAssertLessThanOrEqual(group.map(\.date).min()!, today.minusDays(3), label) }
                    }
                } else {
                    XCTAssertEqual(morning.activeSeries, pid, label)
                    XCTAssertTrue((1...2).contains(Set(prior.map(\.date)).count), label)
                }
                streak = previous == pid ? streak + 1 : 1
                row.longestRepeat = max(row.longestRepeat, streak)
                if !skip {
                    let refused = (n == 14 && d % 2 == 1) || (n == 15 && d < 7) || n == 16
                    var reaction = Reaction.good
                    if n == 17 && d % 10 == 0 { reaction = .unsure }
                    if (n == 18 && rng.next() % 8 == 0) || (n == 20 && d == 0) { reaction = .reaction }
                    let actual = n == 22 && d == 0 ? "zucchini" : pid
                    let count = d == 0 ? [23: 3, 24: 2][n] ?? 1 : 1
                    for _ in 0..<count { add(actual, today, reaction, refused: refused) }
                    action = "\(actual)*\(count):\(refused ? "refused" : reaction.rawValue)"
                }
            }
            previous = ["Continue", "Try"].contains(rec.kindName) ? pid : ""
            let evening = recommend().recommendation
            if action != "-" { XCTAssertEqual(evening.kindName, entries[0].hasReaction ? "Wait" : "Done", label) }
            let stats = FeedingStats.build(entries: entries, marks: marks, today: today)
            let trials = entries.filter { $0.amount != .refused }
            let byProduct = Dictionary(grouping: trials, by: \.productId)
            var expected = Set(marks.compactMap { $0.value == .known ? $0.key : nil })
            for (id, history) in byProduct {
                if history.contains(where: { $0.hasReaction }) { expected.remove(id) }
                else if Set(history.map(\.date)).count >= 3 { expected.insert(id) }
                else if marks[id] == nil && stats.introduced.contains(id) { early.insert(id) }
            }
            XCTAssertEqual(Set(stats.introduced), expected, label)
            XCTAssertEqual(stats.months.reduce(0) { $0 + $1.totalTries }, trials.count, label)
            XCTAssertEqual(stats.months.reduce(0) { $0 + $1.activeDays }, Set(trials.map(\.date)).count, label)
            let reminder = ReminderInput(now: today.atTime(LocalTime(9, 0)), enabled: true,
                onboardedAt: start.atTime(LocalTime(7, 0)), childName: name, entries: entries, marks: marks, productNames: [:],
                readyForNewFoods: rec.kindName != "NotReady",
                blockedProducts: Set(RecTestKit.catalog.filter { $0.containsKnownAllergen(child.profile.knownAllergens) }.map(\.id)))
            let pending = ReminderRules.plan(reminder).filter { $0.fireAt.date == today }
            if evening.kindName == "Done" && !pending.isEmpty { row.reminderConflicts += 1 }
            if evening.kindName == "Wait" || evening.kindName == "Done" { XCTAssertTrue(pending.isEmpty, label) }
            row.introduced = stats.introduced.count
            row.sameDayProducts = early.count
            row.trials = trials.count
            row.refused = entries.count - trials.count
            row.reactions = trials.filter(\.hasReaction).count
            let messages = pending.map { $0.productIds.first ?? "first" }.joined(separator: "|")
            trace += "\(n),\(today.iso),\(rec.kindName),\(pid),\(action),\(evening.kindName),\(row.trials),\(row.introduced),\(early.sorted().joined(separator: "|")),\(messages)\n"
        }
        XCTAssertEqual(row.sameDayProducts, 0)
        if n == 16 { XCTAssertEqual(row.longestRepeat, 2) }
        return row
    }
}
