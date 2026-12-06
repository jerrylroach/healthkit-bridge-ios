import SwiftUI
import HealthBridgeKit
import HealthBridgeUI

@main
struct HealthBridgeApp: App {
    /// Simulator and previews use synthetic data; a device build reads HealthKit.
    private var provider: HealthDataProvider {
        #if targetEnvironment(simulator)
        SampleDataProvider()
        #else
        HealthKitProvider()
        #endif
    }

    var body: some Scene {
        WindowGroup { DashboardView(provider: provider) }
    }
}
