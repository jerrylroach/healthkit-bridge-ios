import SwiftUI
import Charts
import HealthBridgeKit

public struct DashboardView: View {
    @State private var model: HealthViewModel
    @AppStorage("syncEnabled") private var syncEnabled = false
    @AppStorage("syncURL") private var syncURL = "http://localhost:8787/sync"
    private let deviceId: String

    public init(provider: HealthDataProvider, deviceId: String = "demo-device") {
        _model = State(initialValue: HealthViewModel(provider: provider))
        self.deviceId = deviceId
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let error = model.loadError {
                        Text(error).foregroundStyle(.red)
                    }
                    SummaryCards(model: model)
                    TrendChart(title: "Steps", unit: "steps", days: model.days,
                               value: { Double($0.steps) }, style: .bar)
                    TrendChart(title: "Resting heart rate", unit: "bpm", days: model.days,
                               value: { $0.restingHeartRate }, style: .line)
                    TrendChart(title: "Sleep", unit: "h", days: model.days,
                               value: { $0.sleepHours }, style: .bar)
                    WorkoutList(workouts: model.workouts)
                    SyncSection(model: model, enabled: $syncEnabled, url: $syncURL, deviceId: deviceId)
                }
                .padding()
            }
            .navigationTitle("HealthBridge")
            .task { await model.load() }
            .refreshable { await model.load() }
        }
    }
}

struct SummaryCards: View {
    let model: HealthViewModel
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            Card(title: "Steps today", value: model.latest.map { $0.steps.formatted() } ?? "-",
                 detail: model.stepsChange.map { String(format: "%+.0f%% vs prior week", $0) } ?? "")
            Card(title: "Resting HR", value: model.averageRestingHR7d.map { String(format: "%.0f bpm", $0) } ?? "-",
                 detail: "7-day average")
            Card(title: "Sleep", value: model.averageSleep7d.map { String(format: "%.1f h", $0) } ?? "-",
                 detail: "7-day average")
            Card(title: "Workouts", value: "\(model.workouts.count)", detail: "last 30 days")
        }
    }
}

struct Card: View {
    let title: String, value: String, detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold())
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

struct TrendChart: View {
    enum Style { case bar, line }
    let title: String, unit: String
    let days: [DailySummary]
    let value: (DailySummary) -> Double?
    let style: Style

    var body: some View {
        VStack(alignment: .leading) {
            Text(title).font(.headline)
            Chart {
                ForEach(days) { d in
                    if let v = value(d) {
                        switch style {
                        case .bar: BarMark(x: .value("Day", d.day, unit: .day), y: .value(unit, v))
                        case .line: LineMark(x: .value("Day", d.day, unit: .day), y: .value(unit, v))
                        }
                    }
                }
            }
            .chartYScale(domain: .automatic(includesZero: style == .bar))
            .frame(height: 140)
        }
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct WorkoutList: View {
    let workouts: [Workout]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recent workouts").font(.headline)
            ForEach(workouts.suffix(5).reversed()) { w in
                HStack {
                    Text(w.kind)
                    Spacer()
                    Text("\(Int(w.durationMinutes)) min").foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct SyncSection: View {
    let model: HealthViewModel
    @Binding var enabled: Bool
    @Binding var url: String
    let deviceId: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Sync to my server", isOn: $enabled).font(.headline)
            Text("Off by default. Health data stays on this device unless you turn this on and tap Sync.")
                .font(.caption).foregroundStyle(.secondary)
            if enabled {
                TextField("Endpoint URL", text: $url)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                Button("Sync now") {
                    guard let endpoint = URL(string: url) else { return }
                    Task { await model.sync(using: SyncClient(endpoint: endpoint), deviceId: deviceId) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.syncState == .syncing)
                Text(status).font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var status: String {
        switch model.syncState {
        case .idle: "Not synced yet"
        case .syncing: "Syncing..."
        case .succeeded(let d): "Last synced \(d.formatted(date: .omitted, time: .shortened))"
        case .failed(let m): "Failed: \(m)"
        }
    }
}
