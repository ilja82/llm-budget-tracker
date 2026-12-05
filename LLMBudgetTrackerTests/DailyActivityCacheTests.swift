import XCTest

final class DailyActivityCacheTests: XCTestCase {
    private let fmt = DayKeyFormatter.make()

    private func date(_ key: String) -> Date {
        fmt.date(from: key) ?? .distantPast
    }

    private func entry(_ key: String, spend: Double = 0) -> DailySpendData {
        DailySpendData(date: key, metrics: SpendMetrics(spend: spend))
    }

    private func key(daysBefore days: Int, of base: String) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let shifted = cal.date(byAdding: .day, value: -days, to: date(base)) ?? .distantPast
        return fmt.string(from: shifted)
    }

    // MARK: - fetchStartDate

    func testEmptyCacheStartsAtFloor() {
        let start = DailyActivityCache.fetchStartDate(today: date("2026-12-05"), cache: [])
        XCTAssertEqual(fmt.string(from: start), "2026-11-03")
    }

    func testRecentCacheStartsTwoDaysBeforeNewest() {
        let cache = [entry("2026-12-01"), entry("2026-12-04"), entry("2026-12-02")]
        let start = DailyActivityCache.fetchStartDate(today: date("2026-12-05"), cache: cache)
        XCTAssertEqual(fmt.string(from: start), "2026-12-02")
    }

    func testOldCacheIsClampedToFloor() {
        let cache = [entry("2026-09-01")]
        let start = DailyActivityCache.fetchStartDate(today: date("2026-12-05"), cache: cache)
        XCTAssertEqual(fmt.string(from: start), "2026-11-03")
    }

    func testUnparsableNewestDateFallsBackToFloor() {
        let cache = [entry("not-a-date")]
        let start = DailyActivityCache.fetchStartDate(today: date("2026-12-05"), cache: cache)
        XCTAssertEqual(fmt.string(from: start), "2026-11-03")
    }

    // MARK: - merge

    func testMergePadsMissingDaysWithZeroEntries() {
        let result = DailyActivityCache.merge(
            cache: [],
            fetched: [entry("2026-12-03", spend: 1.5)],
            startDate: date("2026-12-01"),
            today: date("2026-12-05")
        )
        XCTAssertEqual(result.map(\.date),
                       ["2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05"])
        XCTAssertEqual(result.map(\.metrics.spend), [0, 0, 1.5, 0, 0])
    }

    func testFetchedOverridesCache() {
        let result = DailyActivityCache.merge(
            cache: [entry("2026-12-04", spend: 1)],
            fetched: [entry("2026-12-04", spend: 2)],
            startDate: date("2026-12-04"),
            today: date("2026-12-04")
        )
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].metrics.spend, 2)
    }

    func testCacheEntryKeptWhenNotFetched() {
        let result = DailyActivityCache.merge(
            cache: [entry("2026-12-02", spend: 3)],
            fetched: [],
            startDate: date("2026-12-04"),
            today: date("2026-12-05")
        )
        XCTAssertEqual(result.map(\.date), ["2026-12-02", "2026-12-04", "2026-12-05"])
        XCTAssertEqual(result[0].metrics.spend, 3)
    }

    func testEntriesWithEmptyDateAreDropped() {
        let result = DailyActivityCache.merge(
            cache: [entry("", spend: 9)],
            fetched: [entry("", spend: 8)],
            startDate: date("2026-12-05"),
            today: date("2026-12-05")
        )
        XCTAssertEqual(result.map(\.date), ["2026-12-05"])
    }

    func testCutoffKeepsDayMinus62AndDropsMinus63() {
        let today = "2026-12-05"
        let kept = key(daysBefore: 62, of: today)
        let dropped = key(daysBefore: 63, of: today)
        let result = DailyActivityCache.merge(
            cache: [entry(dropped, spend: 1), entry(kept, spend: 1)],
            fetched: [],
            startDate: date(today),
            today: date(today)
        )
        XCTAssertEqual(result.first?.date, kept)
        XCTAssertFalse(result.contains { $0.date == dropped })
    }

    func testNoPaddingOutsideStartAndToday() {
        let result = DailyActivityCache.merge(
            cache: [entry("2026-11-20", spend: 1)],
            fetched: [],
            startDate: date("2026-12-03"),
            today: date("2026-12-04")
        )
        XCTAssertEqual(result.map(\.date), ["2026-11-20", "2026-12-03", "2026-12-04"])
    }

    func testOutputIsSortedAscending() {
        let result = DailyActivityCache.merge(
            cache: [entry("2026-12-05"), entry("2026-12-01")],
            fetched: [entry("2026-12-03"), entry("2026-11-30")],
            startDate: date("2026-12-05"),
            today: date("2026-12-05")
        )
        XCTAssertEqual(result.map(\.date), result.map(\.date).sorted())
        XCTAssertEqual(result.count, 4)
    }
}
