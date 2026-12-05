import Foundation

enum BudgetPeriod {
    static func periodStart(for info: BudgetInfo, calendar: Calendar) -> Date? {
        guard let resetAt = info.budgetResetAt,
              let dur = info.budgetDuration, let days = BudgetDuration.days(dur) else { return nil }
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        guard let utcStart = utcCal.date(byAdding: .day, value: -days, to: resetAt) else { return nil }
        let components = utcCal.dateComponents([.year, .month, .day], from: utcStart)
        var localCal = Calendar(identifier: .gregorian)
        localCal.timeZone = calendar.timeZone
        return localCal.date(from: components)
    }

    static func safeSpendLine(
        info: BudgetInfo?,
        dailySpend: [(date: Date, amount: Double)],
        periodStart billingStart: Date?,
        now: Date,
        calendar: Calendar
    ) -> [(date: Date, amount: Double)] {
        guard let info,
              let maxBudget = info.maxBudget, maxBudget > 0,
              let resetAt = info.budgetResetAt,
              let billingStart else { return [] }

        let today = calendar.startOfDay(for: now)
        let windowEnd = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let daysInWindow = calendar.dateComponents([.day], from: billingStart, to: windowEnd).day ?? 0
        guard daysInWindow > 0 else { return [] }

        let spendByDay = Dictionary(uniqueKeysWithValues: dailySpend.map {
            (calendar.startOfDay(for: $0.date), $0.amount)
        })

        var cumulativeSpend = 0.0
        var line: [(date: Date, amount: Double)] = []
        let billingEnd = calendar.startOfDay(for: resetAt)

        for dayOffset in 0..<daysInWindow {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: billingStart) else { continue }
            let daysRemainingInBillingPeriod = max(
                calendar.dateComponents([.day], from: date, to: billingEnd).day ?? 1, 1
            )
            let remainingBudget = max(maxBudget - cumulativeSpend, 0)
            let safeAmount = remainingBudget / Double(daysRemainingInBillingPeriod)
            line.append((date: date, amount: safeAmount))

            if date < today {
                cumulativeSpend += spendByDay[date] ?? 0
            } else {
                cumulativeSpend += safeAmount
            }
        }

        return line
    }
}

extension PacingInfo {
    static func make(from info: BudgetInfo, now: Date, calendar: Calendar) -> PacingInfo? {
        guard let maxBudget = info.maxBudget, maxBudget > 0,
              let resetAt = info.budgetResetAt,
              let durationStr = info.budgetDuration,
              let totalDays = BudgetDuration.days(durationStr) else { return nil }

        let startDate = calendar.date(byAdding: .day, value: -totalDays, to: resetAt) ?? now
        let daysPassed = min(
            max(1, calendar.dateComponents([.day], from: startDate, to: now).day ?? 1),
            totalDays
        )
        let daysRemaining = max(0, calendar.dateComponents([.day], from: now, to: resetAt).day ?? 0)
        let expectedUse = maxBudget * (Double(daysPassed) / Double(totalDays))
        let dailyRate = info.spend / Double(daysPassed)
        let predictedTotal = dailyRate * Double(totalDays)

        return PacingInfo(
            spend: info.spend,
            maxBudget: maxBudget,
            daysRemaining: daysRemaining,
            totalDays: totalDays,
            daysPassed: daysPassed,
            expectedUse: expectedUse,
            predictedTotal: predictedTotal
        )
    }
}
