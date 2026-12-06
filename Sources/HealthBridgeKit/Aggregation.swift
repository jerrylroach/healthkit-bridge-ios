import Foundation

public enum Aggregation {
    /// Merge overlapping/adjacent intervals so multi-source sleep isn't double counted.
    public static func mergeIntervals(_ intervals: [SleepInterval]) -> [SleepInterval] {
        let sorted = intervals.filter { $0.end > $0.start }.sorted { $0.start < $1.start }
        var out: [SleepInterval] = []
        for i in sorted {
            if let last = out.last, i.start <= last.end {
                out[out.count - 1] = SleepInterval(start: last.start, end: max(last.end, i.end))
            } else {
                out.append(i)
            }
        }
        return out
    }

    /// Sleep hours per day. A sleep interval is attributed to the day it ENDS on
    /// (the morning you wake up), the convention most sleep apps use.
    public static func sleepHoursByDay(_ intervals: [SleepInterval], calendar: Calendar = .current) -> [Date: Double] {
        var result: [Date: Double] = [:]
        for i in mergeIntervals(intervals) {
            let day = calendar.startOfDay(for: i.end)
            result[day, default: 0] += i.end.timeIntervalSince(i.start) / 3600
        }
        return result
    }

    /// Combine raw provider values into one summary per day in `window`
    /// (days with no data still appear, with zeros / nil HR).
    public static func summaries(
        window: DateWindow,
        steps: [DailyValue],
        restingHR: [DailyValue],
        sleep: [SleepInterval],
        calendar: Calendar = .current
    ) -> [DailySummary] {
        var stepsByDay: [Date: Double] = [:]
        for s in steps { stepsByDay[calendar.startOfDay(for: s.day), default: 0] += s.value }
        // Multiple resting-HR readings in a day: average them.
        var hrAcc: [Date: (sum: Double, n: Int)] = [:]
        for h in restingHR {
            let d = calendar.startOfDay(for: h.day)
            let a = hrAcc[d] ?? (0, 0)
            hrAcc[d] = (a.sum + h.value, a.n + 1)
        }
        let sleepByDay = sleepHoursByDay(sleep, calendar: calendar)

        var days: [DailySummary] = []
        var cursor = calendar.startOfDay(for: window.start)
        while cursor < window.end {
            let hr = hrAcc[cursor].map { $0.sum / Double($0.n) }
            days.append(DailySummary(
                day: cursor,
                steps: Int(stepsByDay[cursor, default: 0].rounded()),
                restingHeartRate: hr,
                sleepHours: sleepByDay[cursor, default: 0]
            ))
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor)!
        }
        return days
    }

    /// Trailing moving average; nil inputs are skipped, and a point is nil if its
    /// window holds no values.
    public static func movingAverage(_ values: [Double?], window: Int) -> [Double?] {
        precondition(window > 0)
        return values.indices.map { i in
            let slice = values[max(0, i - window + 1)...i].compactMap { $0 }
            return slice.isEmpty ? nil : slice.reduce(0, +) / Double(slice.count)
        }
    }

    /// Mean of non-nil values, or nil if there are none.
    public static func mean(_ values: [Double?]) -> Double? {
        let v = values.compactMap { $0 }
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }

    /// Percent change of the last `n` days' mean vs the `n` days before it.
    public static func percentChange(_ values: [Double?], recent n: Int) -> Double? {
        guard values.count >= 2 * n else { return nil }
        let recent = mean(Array(values.suffix(n)))
        let prior = mean(Array(values.dropLast(n).suffix(n)))
        guard let r = recent, let p = prior, p != 0 else { return nil }
        return (r - p) / p * 100
    }
}
