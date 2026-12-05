import XCTest

final class PacingMathTests: XCTestCase {
    private let iso: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private func date(_ string: String) -> Date {
        guard let value = iso.date(from: string) else { fatalError("bad date \(string)") }
        return value
    }

    private func calendar(_ zone: String) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        guard let tz = TimeZone(identifier: zone) else { fatalError("bad zone \(zone)") }
        cal.timeZone = tz
        return cal
    }

    private func info(
        spend: Double = 20,
        maxBudget: Double? = 100,
        duration: String? = "30d",
        resetAt: String? = "2026-02-01T00:00:00Z"
    ) -> BudgetInfo {
        BudgetInfo(
            userId: "u",
            spend: spend,
            maxBudget: maxBudget,
            budgetDuration: duration,
            budgetResetAt: resetAt.map(date),
            userEmail: nil
        )
    }

    func testPacingWithBudget() throws {
        let pacing = try XCTUnwrap(PacingInfo.make(
            from: info(), now: date("2026-01-11T00:00:00Z"), calendar: calendar("UTC")
        ))
        XCTAssertEqual(pacing.totalDays, 30)
        XCTAssertEqual(pacing.daysPassed, 9)
        XCTAssertEqual(pacing.daysRemaining, 21)
        XCTAssertEqual(pacing.expectedUse, 30, accuracy: 1e-9)
        XCTAssertEqual(pacing.predictedTotal, 20.0 / 9.0 * 30.0, accuracy: 1e-9)
        XCTAssertEqual(pacing.maxBudget, 100)
        XCTAssertEqual(pacing.spend, 20)
    }

    func testPacingNilWithoutBudgetResetOrDuration() {
        let now = date("2026-01-11T00:00:00Z")
        let utc = calendar("UTC")
        XCTAssertNil(PacingInfo.make(from: info(maxBudget: nil), now: now, calendar: utc))
        XCTAssertNil(PacingInfo.make(from: info(maxBudget: 0), now: now, calendar: utc))
        XCTAssertNil(PacingInfo.make(from: info(resetAt: nil), now: now, calendar: utc))
        XCTAssertNil(PacingInfo.make(from: info(duration: nil), now: now, calendar: utc))
        XCTAssertNil(PacingInfo.make(from: info(duration: "indefinite"), now: now, calendar: utc))
    }

    func testDaysPassedClampsToOne() throws {
        let pacing = try XCTUnwrap(PacingInfo.make(
            from: info(), now: date("2026-01-02T12:00:00Z"), calendar: calendar("UTC")
        ))
        XCTAssertEqual(pacing.daysPassed, 1)
    }

    func testDaysPassedClampsToTotalDaysAndRemainingFloorsAtZero() throws {
        let pacing = try XCTUnwrap(PacingInfo.make(
            from: info(), now: date("2026-02-05T00:00:00Z"), calendar: calendar("UTC")
        ))
        XCTAssertEqual(pacing.daysPassed, 30)
        XCTAssertEqual(pacing.daysRemaining, 0)
    }

    func testPeriodStartMapsUTCDateToLocalMidnight() {
        let budget = info(resetAt: "2026-02-01T03:00:00Z")
        XCTAssertEqual(
            BudgetPeriod.periodStart(for: budget, calendar: calendar("America/Los_Angeles")),
            date("2026-01-02T08:00:00Z")
        )
        XCTAssertEqual(
            BudgetPeriod.periodStart(for: budget, calendar: calendar("Asia/Tokyo")),
            date("2026-01-01T15:00:00Z")
        )
        XCTAssertEqual(
            BudgetPeriod.periodStart(for: budget, calendar: calendar("UTC")),
            date("2026-01-02T00:00:00Z")
        )
    }

    func testPeriodStartNilWithoutResetOrDuration() {
        let utc = calendar("UTC")
        XCTAssertNil(BudgetPeriod.periodStart(for: info(resetAt: nil), calendar: utc))
        XCTAssertNil(BudgetPeriod.periodStart(for: info(duration: nil), calendar: utc))
        XCTAssertNil(BudgetPeriod.periodStart(for: info(duration: "indefinite"), calendar: utc))
    }

    func testSafeSpendLineEmptyWithoutBudget() {
        let utc = calendar("UTC")
        let start = date("2026-01-01T00:00:00Z")
        let now = date("2026-01-03T10:00:00Z")
        XCTAssertTrue(BudgetPeriod.safeSpendLine(
            info: nil, dailySpend: [], periodStart: start, now: now, calendar: utc
        ).isEmpty)
        XCTAssertTrue(BudgetPeriod.safeSpendLine(
            info: info(maxBudget: nil), dailySpend: [], periodStart: start, now: now, calendar: utc
        ).isEmpty)
        XCTAssertTrue(BudgetPeriod.safeSpendLine(
            info: info(maxBudget: 30), dailySpend: [], periodStart: nil, now: now, calendar: utc
        ).isEmpty)
    }

    func testSafeSpendLineEmptyWhenPeriodStartsAfterToday() {
        let line = BudgetPeriod.safeSpendLine(
            info: info(maxBudget: 30, duration: "3d", resetAt: "2026-01-04T00:00:00Z"),
            dailySpend: [],
            periodStart: date("2026-01-10T00:00:00Z"),
            now: date("2026-01-03T10:00:00Z"),
            calendar: calendar("UTC")
        )
        XCTAssertTrue(line.isEmpty)
    }

    func testSafeSpendLineUsesRealSpendForPastDaysAndSafeAmountForToday() {
        let line = BudgetPeriod.safeSpendLine(
            info: info(maxBudget: 30, duration: "3d", resetAt: "2026-01-04T00:00:00Z"),
            dailySpend: [(date: date("2026-01-01T15:00:00Z"), amount: 4)],
            periodStart: date("2026-01-01T00:00:00Z"),
            now: date("2026-01-03T10:00:00Z"),
            calendar: calendar("UTC")
        )
        XCTAssertEqual(line.map(\.date), [
            date("2026-01-01T00:00:00Z"), date("2026-01-02T00:00:00Z"), date("2026-01-03T00:00:00Z")
        ])
        XCTAssertEqual(line.map(\.amount), [10, 13, 26])
    }
}
