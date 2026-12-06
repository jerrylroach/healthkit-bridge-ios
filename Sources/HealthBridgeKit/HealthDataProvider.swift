import Foundation

/// Abstraction over the source of health data. The app talks only to this
/// protocol, so HealthKit, sample data, or test doubles are interchangeable.
public protocol HealthDataProvider: Sendable {
    /// Ask for read access. Returns normally even if the user denies; HealthKit
    /// deliberately hides read-permission status, so denial shows up as empty data.
    func requestAuthorization() async throws
    func dailySteps(in window: DateWindow) async throws -> [DailyValue]
    func dailyRestingHeartRate(in window: DateWindow) async throws -> [DailyValue]
    func sleepIntervals(in window: DateWindow) async throws -> [SleepInterval]
    func workouts(in window: DateWindow) async throws -> [Workout]
}
