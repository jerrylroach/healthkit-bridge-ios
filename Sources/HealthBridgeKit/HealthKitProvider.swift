#if canImport(HealthKit) && os(iOS)
import HealthKit

/// Reads real data from HealthKit. Only compiled on iOS; not exercised by the
/// command-line test suite (see README "What was verified").
public final class HealthKitProvider: HealthDataProvider, @unchecked Sendable {
    // HKHealthStore is documented thread-safe; hence @unchecked Sendable.
    private let store = HKHealthStore()
    private let calendar: Calendar

    public init(calendar: Calendar = .current) { self.calendar = calendar }

    private var readTypes: Set<HKObjectType> {
        [HKQuantityType(.stepCount), HKQuantityType(.restingHeartRate),
         HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()]
    }

    public func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(toShare: [], read: readTypes)
    }

    private func predicate(_ w: DateWindow) -> NSPredicate {
        HKQuery.predicateForSamples(withStart: w.start, end: w.end, options: [])
    }

    private func dailyStatistics(_ id: HKQuantityTypeIdentifier, unit: HKUnit, options: HKStatisticsOptions,
                                 window: DateWindow) async throws -> [DailyValue] {
        let type = HKQuantityType(id)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: type, predicate: predicate(window)),
            options: options,
            anchorDate: calendar.startOfDay(for: window.start),
            intervalComponents: DateComponents(day: 1))
        let collection = try await descriptor.result(for: store)
        var out: [DailyValue] = []
        collection.enumerateStatistics(from: window.start, to: window.end) { stats, _ in
            let q = options.contains(.cumulativeSum) ? stats.sumQuantity() : stats.averageQuantity()
            if let q { out.append(DailyValue(day: stats.startDate, value: q.doubleValue(for: unit))) }
        }
        return out
    }

    public func dailySteps(in window: DateWindow) async throws -> [DailyValue] {
        try await dailyStatistics(.stepCount, unit: .count(), options: .cumulativeSum, window: window)
    }

    public func dailyRestingHeartRate(in window: DateWindow) async throws -> [DailyValue] {
        try await dailyStatistics(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()),
                                  options: .discreteAverage, window: window)
    }

    public func sleepIntervals(in window: DateWindow) async throws -> [SleepInterval] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate(window))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let asleep: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue,
        ]
        return try await descriptor.result(for: store)
            .filter { asleep.contains($0.value) }
            .map { SleepInterval(start: $0.startDate, end: $0.endDate) }
    }

    public func workouts(in window: DateWindow) async throws -> [Workout] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate(window))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        return try await descriptor.result(for: store).map { w in
            Workout(id: w.uuid,
                    kind: w.workoutActivityType.displayName,
                    start: w.startDate,
                    durationMinutes: w.duration / 60,
                    energyKcal: w.statistics(for: HKQuantityType(.activeEnergyBurned))?
                        .sumQuantity()?.doubleValue(for: .kilocalorie()))
        }
    }
}

private extension HKWorkoutActivityType {
    var displayName: String {
        switch self {
        case .running: "Running"
        case .cycling: "Cycling"
        case .walking: "Walking"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .swimming: "Swimming"
        default: "Workout"
        }
    }
}
#endif
