import Foundation

/// A single day's rolled-up health numbers.
public struct DailySummary: Codable, Equatable, Sendable, Identifiable {
    public var id: Date { day }
    /// Start of the calendar day (in the calendar used for aggregation).
    public let day: Date
    public let steps: Int
    public let restingHeartRate: Double?
    public let sleepHours: Double

    public init(day: Date, steps: Int, restingHeartRate: Double?, sleepHours: Double) {
        self.day = day
        self.steps = steps
        self.restingHeartRate = restingHeartRate
        self.sleepHours = sleepHours
    }
}

/// A raw per-day numeric reading from a provider (steps total, resting HR, ...).
public struct DailyValue: Equatable, Sendable {
    public let day: Date
    public let value: Double
    public init(day: Date, value: Double) { self.day = day; self.value = value }
}

/// A raw "asleep" interval. Providers may return overlapping intervals
/// (e.g. several devices); aggregation merges them.
public struct SleepInterval: Equatable, Sendable {
    public let start: Date
    public let end: Date
    public init(start: Date, end: Date) { self.start = start; self.end = end }
}

public struct Workout: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let kind: String
    public let start: Date
    public let durationMinutes: Double
    public let energyKcal: Double?

    public init(id: UUID = UUID(), kind: String, start: Date, durationMinutes: Double, energyKcal: Double?) {
        self.id = id; self.kind = kind; self.start = start
        self.durationMinutes = durationMinutes; self.energyKcal = energyKcal
    }
}

public struct DateWindow: Equatable, Sendable {
    public let start: Date
    public let end: Date
    public init(start: Date, end: Date) { self.start = start; self.end = end }

    /// The last `days` calendar days ending at (and including) the day of `now`.
    public static func lastDays(_ days: Int, endingAt now: Date, calendar: Calendar = .current) -> DateWindow {
        let endDay = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: endDay)!
        let end = calendar.date(byAdding: .day, value: 1, to: endDay)!
        return DateWindow(start: start, end: end)
    }
}

/// Wire format sent to the receiver.
public struct SyncPayload: Codable, Equatable, Sendable {
    public let deviceId: String
    public let generatedAt: Date
    public let days: [DailySummary]
    public let workouts: [Workout]

    public init(deviceId: String, generatedAt: Date, days: [DailySummary], workouts: [Workout]) {
        self.deviceId = deviceId; self.generatedAt = generatedAt
        self.days = days; self.workouts = workouts
    }
}

public enum PayloadCoding {
    public static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }
    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
