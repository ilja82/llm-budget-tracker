import Foundation

enum DailyActivityCache {
    private static let refetchGraceDays = 2
    private static let floorDays = 32
    private static let retentionDays = 62

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        return cal
    }

    static func load(forUser userId: String? = nil) -> [DailySpendData] {
        let key = StorageKeys.App.dailyActivityCache
        let data: Data?
        do {
            data = try EncryptedStore.data(forKey: key)
        } catch EncryptedStoreError.decryptionFailed,
                EncryptedStoreError.keyUnavailable {
            EncryptedStore.remove(forKey: key)
            return []
        } catch {
            return []
        }
        guard let data else { return [] }
        if let envelope = try? JSONDecoder().decode(CachedActivityEnvelope.self, from: data) {
            guard let items = envelope.items(forUser: userId) else {
                EncryptedStore.remove(forKey: key)
                return []
            }
            return items
        }
        EncryptedStore.remove(forKey: key)
        return []
    }

    static func save(_ items: [DailySpendData], userId: String) {
        let key = StorageKeys.App.dailyActivityCache
        let envelope = CachedActivityEnvelope(userId: userId, items: items)
        do {
            let encoded = try JSONEncoder().encode(envelope)
            try EncryptedStore.set(encoded, forKey: key)
        } catch {
            EncryptedStore.remove(forKey: key)
        }
    }

    static func clear() {
        EncryptedStore.remove(forKey: StorageKeys.App.dailyActivityCache)
    }

    static func fetchStartDate(today: Date, cache: [DailySpendData]) -> Date {
        let cal = utcCalendar
        let floor = cal.date(byAdding: .day, value: -floorDays, to: today) ?? today
        guard !cache.isEmpty else { return floor }
        let lastDateStr = cache.map(\.date).max() ?? ""
        let cacheMax = DayKeyFormatter.make().date(from: lastDateStr) ?? floor
        let grace = cal.date(byAdding: .day, value: -refetchGraceDays, to: cacheMax) ?? cacheMax
        return max(grace, floor)
    }

    static func merge(
        cache: [DailySpendData],
        fetched: [DailySpendData],
        startDate: Date,
        today: Date
    ) -> [DailySpendData] {
        var merged: [String: DailySpendData] = [:]
        for entry in cache where !entry.date.isEmpty { merged[entry.date] = entry }
        for entry in fetched where !entry.date.isEmpty { merged[entry.date] = entry }

        let cal = utcCalendar
        let fmt = DayKeyFormatter.make()
        var cursor = cal.startOfDay(for: startDate)
        let end = cal.startOfDay(for: today)
        while cursor <= end {
            let key = fmt.string(from: cursor)
            if merged[key] == nil {
                merged[key] = DailySpendData(date: key, metrics: SpendMetrics(), breakdown: nil)
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }

        let cutoff = cal.date(byAdding: .day, value: -retentionDays, to: today) ?? today
        let cutoffStr = fmt.string(from: cutoff)
        return merged.values
            .filter { $0.date >= cutoffStr }
            .sorted { $0.date < $1.date }
    }
}
