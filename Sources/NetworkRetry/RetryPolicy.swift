//
//  RetryPolicy.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import Foundation

/// Decides whether a failed attempt is retried and how long to wait first.
/// Holds no per-request state, so one policy can be shared by every request.
public struct RetryPolicy: RetryPolicyProviding {

    /// Upper bound on retries, whatever the caller configures.
    public static let hardLimit = 5

    /// Retries after the first attempt: 3 means up to 4 requests.
    public let maxRetries: Int
    public let baseDelay: TimeInterval
    public let maxDelay: TimeInterval

    public init(
        maxRetries: Int = 3,
        baseDelay: TimeInterval = 0.5,
        maxDelay: TimeInterval = 8
    ) {
        self.maxRetries = min(max(0, maxRetries), Self.hardLimit)
        self.baseDelay = max(0, baseDelay)
        self.maxDelay = max(0, maxDelay)
    }

    public func shouldRetry(error: NetworkError, request: URLRequest, attempt: Int) -> Bool {
        isTemporary(error) && isSafeToRepeat(request) && attempt <= maxRetries
    }

    /// Exponential backoff (0.5s, 1s, 2s...), capped at `maxDelay`. Jitter picks
    /// a value between half and full, so clients do not all retry together.
    public func delay(forAttempt attempt: Int) -> TimeInterval {
        let ceiling = min(maxDelay, baseDelay * pow(2, Double(attempt - 1)))
        return Double.random(in: (ceiling / 2)...ceiling)
    }
}

extension RetryPolicy {

    private func isTemporary(_ error: NetworkError) -> Bool {
        switch error {
        case .timeout, .noInternet:
            return true
        case .serverError(let statusCode):
            return [500, 502, 503, 504].contains(statusCode)
        case .httpError(let statusCode):
            return [408, 429].contains(statusCode)
        case .transportError(let error):
            return (error as? URLError)?.code == .networkConnectionLost
        case .unauthorized, .badRequest, .cancelled, .invalidResponse:
            return false
        }
    }

    /// A timed-out POST may already have succeeded on the server, so it is only
    /// repeated when an idempotency key lets the server spot the duplicate.
    private func isSafeToRepeat(_ request: URLRequest) -> Bool {
        if request.value(forHTTPHeaderField: HTTPHeader.idempotencyKey) != nil {
            return true
        }
        return ["GET", "PUT", "DELETE"].contains(request.httpMethod ?? "GET")
    }
}
