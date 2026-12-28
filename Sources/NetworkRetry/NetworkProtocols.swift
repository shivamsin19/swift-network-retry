//
//  NetworkProtocols.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import Foundation

public protocol NetworkCancellable: AnyObject {
    func cancel()
}

extension URLSessionTask: NetworkCancellable {}

public protocol NetworkExecuting {
    func execute(
        request: URLRequest,
        completion: @escaping (Result<(Data, URLResponse), NetworkError>) -> Void
    ) -> NetworkCancellable
}

public protocol RequestBuilder {
    func buildRequest(from endpoint: EndPoint) throws -> URLRequest
}

public protocol RetryPolicyProviding {
    func shouldRetry(
        error: NetworkError,
        request: URLRequest,
        attempt: Int
    ) -> Bool

    /// Seconds to wait after the given attempt (starting at 1) fails.
    func delay(forAttempt attempt: Int) -> TimeInterval
}

public protocol ResponseDecoding {
    func decode<T: Decodable>(
        _ type: T.Type,
        from data: Data
    ) throws -> T
}

extension JSONDecoder: ResponseDecoding {}

enum HTTPHeader {
    static let idempotencyKey = "Idempotency-Key"
}

public enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

public protocol EndPoint {
    var baseUrl: URL { get }
    var path: String { get }
    var method: HTTPMethod { get }
    var headers: [String: String] { get }
    var body: Data? { get }

    /// Create one key per user action. Every retry of that action reuses it.
    var idempotencyKey: String? { get }
}

extension EndPoint {
    public var idempotencyKey: String? { nil }
}
