//
//  NetworkClient.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import Foundation

public final class NetworkClient {

    private let requestBuilder: RequestBuilder
    private let executor: NetworkExecuting
    private let decoder: ResponseDecoding
    private let retryPolicy: RetryPolicyProviding
    private let callbackQueue: DispatchQueue

    public init(
        requestBuilder: RequestBuilder = DefaultRequestBuilder(),
        executor: NetworkExecuting = NetworkExecutor(session: .shared),
        decoder: ResponseDecoding = JSONDecoder(),
        retryPolicy: RetryPolicyProviding = RetryPolicy(),
        callbackQueue: DispatchQueue = .main
    ) {
        self.requestBuilder = requestBuilder
        self.executor = executor
        self.decoder = decoder
        self.retryPolicy = retryPolicy
        self.callbackQueue = callbackQueue
    }
}

extension NetworkClient {

    /// Calls `completion` exactly once, on `callbackQueue`.
    /// - Returns: A handle that cancels the call, including any pending retry,
    ///   or nil if the request could not be built.
    @discardableResult
    public func perform<T: Decodable>(
        _ endpoint: EndPoint,
        responseType: T.Type,
        completion: @escaping (Result<T, Error>) -> Void
    ) -> NetworkCancellable? {
        let request: URLRequest
        do {
            request = try requestBuilder.buildRequest(from: endpoint)
        } catch {
            callbackQueue.async { completion(.failure(error)) }
            return nil
        }

        let retryableRequest = RetryableRequest(
            request: request,
            executor: executor,
            retryPolicy: retryPolicy
        ) { [decoder, callbackQueue] result in
            // Decoding happens here, off the main thread.
            let decoded = Result<T, Error> {
                try decoder.decode(T.self, from: result.get().0)
            }
            callbackQueue.async { completion(decoded) }
        }
        retryableRequest.start()
        return retryableRequest
    }
}
