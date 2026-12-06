import Testing
import Foundation
@testable import HealthBridgeKit

private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}
private func date(_ s: String) -> Date {
    let f = ISO8601DateFormatter(); return f.date(from: s)!
}

@Suite struct AggregationTests {
    @Test func mergesOverlappingSleep() {
        let merged = Aggregation.mergeIntervals([
            SleepInterval(start: date("2026-01-02T01:00:00Z"), end: date("2026-01-02T05:00:00Z")),
            SleepInterval(start: date("2026-01-01T23:00:00Z"), end: date("2026-01-02T03:00:00Z")),
            SleepInterval(start: date("2026-01-02T06:00:00Z"), end: date("2026-01-02T07:00:00Z")),
        ])
        #expect(merged.count == 2)
        #expect(merged[0].start == date("2026-01-01T23:00:00Z"))
        #expect(merged[0].end == date("2026-01-02T05:00:00Z"))
    }

    @Test func sleepAttributedToWakeDay() {
        let hours = Aggregation.sleepHoursByDay(
            [SleepInterval(start: date("2026-01-01T23:00:00Z"), end: date("2026-01-02T07:00:00Z"))], calendar: cal)
        #expect(hours[date("2026-01-02T00:00:00Z")] == 8)
        #expect(hours[date("2026-01-01T00:00:00Z")] == nil)
    }

    @Test func summariesFillMissingDaysAndAverageHR() {
        let w = DateWindow.lastDays(3, endingAt: date("2026-01-03T12:00:00Z"), calendar: cal)
        let d1 = date("2026-01-01T00:00:00Z"), d3 = date("2026-01-03T00:00:00Z")
        let s = Aggregation.summaries(
            window: w,
            steps: [DailyValue(day: d1.addingTimeInterval(3600), value: 1000), DailyValue(day: d1.addingTimeInterval(7200), value: 500)],
            restingHR: [DailyValue(day: d3, value: 60), DailyValue(day: d3, value: 64)],
            sleep: [], calendar: cal)
        #expect(s.count == 3)
        #expect(s[0].steps == 1500)
        #expect(s[1].steps == 0)
        #expect(s[1].restingHeartRate == nil)
        #expect(s[2].restingHeartRate == 62)
    }

    @Test func movingAverageSkipsNils() {
        let r = Aggregation.movingAverage([2, nil, 4, 6], window: 2)
        #expect(r == [2, 2, 4, 5])
    }

    @Test func percentChangeComparesWeeks() {
        let v: [Double?] = Array(repeating: 100, count: 7) + Array(repeating: 150, count: 7)
        #expect(Aggregation.percentChange(v, recent: 7) == 50)
        #expect(Aggregation.percentChange([1, 2, 3], recent: 7) == nil)
    }

    @Test func sampleProviderIsDeterministicAndSynthetic() async throws {
        let p = SampleDataProvider(seed: 1, calendar: cal)
        let w = DateWindow.lastDays(14, endingAt: date("2026-01-14T12:00:00Z"), calendar: cal)
        let a = try await p.dailySteps(in: w), b = try await p.dailySteps(in: w)
        #expect(a == b)
        #expect(a.count == 14)
        #expect(a.allSatisfy { $0.value > 3_000 && $0.value < 14_000 })
    }
}
