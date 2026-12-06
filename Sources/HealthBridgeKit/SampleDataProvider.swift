import Foundation

/// Deterministic synthetic data for simulator, previews, demos and tests.
/// Nothing here comes from a real person.
public struct SampleDataProvider: HealthDataProvider {
    public let seed: UInt64
    public let calendar: Calendar

    public init(seed: UInt64 = 42, calendar: Calendar = .current) {
        self.seed = seed
        self.calendar = calendar
    }

    public func requestAuthorization() async throws {}

    private func days(in window: DateWindow) -> [Date] {
        var out: [Date] = []
        var d = calendar.startOfDay(for: window.start)
        while d < window.end {
            out.append(d)
            d = calendar.date(byAdding: .day, value: 1, to: d)!
        }
        return out
    }

    /// Stable pseudo-random in [0,1) from the day number, a salt and the seed.
    private func noise(_ day: Date, _ salt: UInt64) -> Double {
        let n = UInt64(bitPattern: Int64(day.timeIntervalSince1970 / 86_400))
        var x = (n &* 0x9E37_79B9_7F4A_7C15) ^ (salt &* 0xBF58_476D_1CE4_E5B9) ^ seed
        x ^= x >> 30; x = x &* 0xBF58_476D_1CE4_E5B9
        x ^= x >> 27; x = x &* 0x94D0_49BB_1331_11EB
        x ^= x >> 31
        return Double(x % 1_000_000) / 1_000_000
    }

    public func dailySteps(in window: DateWindow) async throws -> [DailyValue] {
        days(in: window).map { d in
            let weekend = calendar.isDateInWeekend(d)
            let base = weekend ? 7_500.0 : 8_800.0
            return DailyValue(day: d, value: (base + (noise(d, 1) - 0.5) * 6_000).rounded())
        }
    }

    public func dailyRestingHeartRate(in window: DateWindow) async throws -> [DailyValue] {
        days(in: window).compactMap { d in
            // ~1 day in 10 has no reading, to exercise nil handling.
            guard noise(d, 2) > 0.1 else { return nil }
            return DailyValue(day: d, value: (58 + (noise(d, 3) - 0.5) * 8).rounded())
        }
    }

    public func sleepIntervals(in window: DateWindow) async throws -> [SleepInterval] {
        days(in: window).map { d in
            let hours = 6.2 + noise(d, 4) * 2.3
            let wake = d.addingTimeInterval(6.5 * 3600 + noise(d, 5) * 3600)
            return SleepInterval(start: wake.addingTimeInterval(-hours * 3600), end: wake)
        }
    }

    public func workouts(in window: DateWindow) async throws -> [Workout] {
        let kinds = ["Running", "Cycling", "Strength", "Walking"]
        return days(in: window).compactMap { d in
            guard noise(d, 6) > 0.55 else { return nil }
            let kind = kinds[Int(noise(d, 7) * Double(kinds.count)) % kinds.count]
            let minutes = (20 + noise(d, 8) * 55).rounded()
            return Workout(
                id: UUID(uuid: uuidBytes(d)),
                kind: kind,
                start: d.addingTimeInterval(17.5 * 3600),
                durationMinutes: minutes,
                energyKcal: (minutes * (5 + noise(d, 9) * 6)).rounded()
            )
        }
    }

    /// Deterministic ids so repeated syncs upsert instead of duplicating.
    private func uuidBytes(_ day: Date) -> uuid_t {
        var b = [UInt8](repeating: 0, count: 16)
        var n = UInt64(bitPattern: Int64(day.timeIntervalSince1970)) ^ seed
        for i in 0..<8 { b[i] = UInt8(n & 0xFF); n >>= 8 }
        return (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], 0, 0, 0, 0, 0, 0, 0, 1)
    }
}
