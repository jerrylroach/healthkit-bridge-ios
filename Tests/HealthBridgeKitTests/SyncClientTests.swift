import Testing
import Foundation
@testable import HealthBridgeKit

/// Scripted transport: returns queued results in order and counts calls.
final class ScriptedTransport: HTTPTransport, @unchecked Sendable {
    enum Step { case status(Int), failure }
    private let lock = NSLock()
    private var steps: [Step]
    private(set) var calls = 0
    private(set) var lastBody: Data?
    init(_ steps: [Step]) { self.steps = steps }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let step: Step = lock.withLock {
            calls += 1; lastBody = request.httpBody
            return steps.isEmpty ? .status(200) : steps.removeFirst()
        }
        switch step {
        case .failure: throw URLError(.notConnectedToInternet)
        case .status(let code):
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!)
        }
    }
}

final class DelayRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var delays: [TimeInterval] = []
    func record(_ d: TimeInterval) { lock.withLock { delays.append(d) } }
}

private let payload = SyncPayload(deviceId: "t", generatedAt: Date(timeIntervalSince1970: 0), days: [], workouts: [])
private let url = URL(string: "http://localhost:8787/sync")!

@Suite struct SyncClientTests {
    private func client(_ t: ScriptedTransport, _ r: DelayRecorder, attempts: Int = 4) -> SyncClient {
        SyncClient(endpoint: url, transport: t,
                   policy: RetryPolicy(maxAttempts: attempts, baseDelay: 1, maxDelay: 4),
                   sleep: { r.record($0) })
    }

    @Test func succeedsFirstTryWithoutSleeping() async throws {
        let t = ScriptedTransport([.status(200)]), r = DelayRecorder()
        let n = try await client(t, r).send(payload)
        #expect(n == 1); #expect(r.delays.isEmpty)
    }

    @Test func retriesServerErrorsWithExponentialBackoffThenSucceeds() async throws {
        let t = ScriptedTransport([.status(503), .failure, .status(429), .status(200)]), r = DelayRecorder()
        let n = try await client(t, r).send(payload)
        #expect(n == 4); #expect(r.delays == [1, 2, 4])
    }

    @Test func backoffIsCapped() {
        let p = RetryPolicy(maxAttempts: 10, baseDelay: 1, maxDelay: 4)
        #expect((1...5).map(p.delay(afterAttempt:)) == [1, 2, 4, 4, 4])
    }

    @Test func doesNotRetryClientErrors() async {
        let t = ScriptedTransport([.status(400)]), r = DelayRecorder()
        await #expect(throws: SyncError.rejected(statusCode: 400)) { try await client(t, r).send(payload) }
        #expect(t.calls == 1); #expect(r.delays.isEmpty)
    }

    @Test func givesUpAfterMaxAttempts() async {
        let t = ScriptedTransport([.status(500), .status(500), .status(500)]), r = DelayRecorder()
        do { _ = try await client(t, r, attempts: 3).send(payload); Issue.record("should throw") }
        catch let SyncError.exhausted(attempts, _) { #expect(attempts == 3) }
        catch { Issue.record("wrong error \(error)") }
        #expect(t.calls == 3); #expect(r.delays == [1, 2])
    }

    @Test func payloadRoundTripsAsJSON() async throws {
        let day = DailySummary(day: Date(timeIntervalSince1970: 86_400), steps: 10, restingHeartRate: nil, sleepHours: 7.5)
        let p = SyncPayload(deviceId: "d", generatedAt: Date(timeIntervalSince1970: 100), days: [day], workouts: [])
        let t = ScriptedTransport([.status(200)])
        try await client(t, DelayRecorder()).send(p)
        let decoded = try PayloadCoding.decoder().decode(SyncPayload.self, from: t.lastBody!)
        #expect(decoded == p)
    }
}
