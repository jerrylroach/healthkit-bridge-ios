import Foundation

/// Network seam so tests never touch a socket.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }
    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

public struct RetryPolicy: Equatable, Sendable {
    public var maxAttempts: Int
    public var baseDelay: TimeInterval
    public var maxDelay: TimeInterval
    public init(maxAttempts: Int = 4, baseDelay: TimeInterval = 0.5, maxDelay: TimeInterval = 8) {
        self.maxAttempts = maxAttempts; self.baseDelay = baseDelay; self.maxDelay = maxDelay
    }
    /// Exponential backoff: base * 2^(attempt-1), capped. `attempt` is 1-based
    /// (the delay applied after the Nth failed attempt).
    public func delay(afterAttempt attempt: Int) -> TimeInterval {
        min(maxDelay, baseDelay * pow(2, Double(attempt - 1)))
    }
}

public enum SyncError: Error, Equatable {
    case rejected(statusCode: Int)       // 4xx: retrying will not help
    case exhausted(attempts: Int, last: String)
}

public struct SyncClient: Sendable {
    public typealias Sleeper = @Sendable (TimeInterval) async throws -> Void

    private let endpoint: URL
    private let transport: HTTPTransport
    private let policy: RetryPolicy
    private let sleep: Sleeper

    public init(endpoint: URL,
                transport: HTTPTransport = URLSessionTransport(),
                policy: RetryPolicy = RetryPolicy(),
                sleep: @escaping Sleeper = { try await Task.sleep(for: .seconds($0)) }) {
        self.endpoint = endpoint; self.transport = transport
        self.policy = policy; self.sleep = sleep
    }

    /// POSTs the payload. Retries network errors, 5xx and 429 with exponential
    /// backoff; other 4xx fail immediately. The server upserts by day/workout id,
    /// so retrying is safe (idempotent). Returns the number of attempts used.
    @discardableResult
    public func send(_ payload: SyncPayload) async throws -> Int {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try PayloadCoding.encoder().encode(payload)

        var lastFailure = ""
        for attempt in 1...policy.maxAttempts {
            do {
                let (_, response) = try await transport.send(request)
                switch response.statusCode {
                case 200..<300: return attempt
                case 429, 500...: lastFailure = "HTTP \(response.statusCode)"
                default: throw SyncError.rejected(statusCode: response.statusCode)
                }
            } catch let e as SyncError {
                throw e
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastFailure = String(describing: error)
            }
            if attempt < policy.maxAttempts {
                try await sleep(policy.delay(afterAttempt: attempt))
            }
        }
        throw SyncError.exhausted(attempts: policy.maxAttempts, last: lastFailure)
    }
}
