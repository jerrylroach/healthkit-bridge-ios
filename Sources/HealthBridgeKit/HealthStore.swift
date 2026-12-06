import Foundation
import Observation

/// Observable state for the UI: loads from a provider, aggregates, optionally syncs.
@MainActor
@Observable
public final class HealthViewModel {
    public enum SyncState: Equatable { case idle, syncing, succeeded(Date), failed(String) }

    public private(set) var days: [DailySummary] = []
    public private(set) var workouts: [Workout] = []
    public private(set) var isLoading = false
    public private(set) var loadError: String?
    public private(set) var syncState: SyncState = .idle

    private let provider: HealthDataProvider
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    public init(provider: HealthDataProvider, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() }) {
        self.provider = provider; self.calendar = calendar; self.now = now
    }

    public func load(days count: Int = 30) async {
        isLoading = true; loadError = nil
        defer { isLoading = false }
        do {
            try await provider.requestAuthorization()
            let window = DateWindow.lastDays(count, endingAt: now(), calendar: calendar)
            async let steps = provider.dailySteps(in: window)
            async let hr = provider.dailyRestingHeartRate(in: window)
            async let sleep = provider.sleepIntervals(in: window)
            async let wk = provider.workouts(in: window)
            days = Aggregation.summaries(window: window, steps: try await steps, restingHR: try await hr,
                                         sleep: try await sleep, calendar: calendar)
            workouts = try await wk
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Only ever called from an explicit user action when sync is enabled.
    public func sync(using client: SyncClient, deviceId: String) async {
        syncState = .syncing
        do {
            try await client.send(SyncPayload(deviceId: deviceId, generatedAt: now(), days: days, workouts: workouts))
            syncState = .succeeded(now())
        } catch {
            syncState = .failed(String(describing: error))
        }
    }

    // MARK: Derived values for cards
    public var latest: DailySummary? { days.last }
    public var stepsChange: Double? { Aggregation.percentChange(days.map { Double($0.steps) }, recent: 7) }
    public var averageSleep7d: Double? { Aggregation.mean(days.suffix(7).map { Optional($0.sleepHours) }) }
    public var averageRestingHR7d: Double? { Aggregation.mean(days.suffix(7).map { $0.restingHeartRate }) }
}
