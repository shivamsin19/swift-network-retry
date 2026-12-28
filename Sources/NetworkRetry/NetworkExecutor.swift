//
//  NetworkExecutor.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import Foundation

/// Makes exactly one HTTP attempt and reports the outcome once.
/// It knows nothing about retries.
public final class NetworkExecutor: NetworkExecuting {

    private let session: URLSession

    public init(session: URLSession) {
        self.session = session
    }

    public func execute(
        request: URLRequest,
        completion: @escaping (Result<(Data, URLResponse), NetworkError>) -> Void
    ) -> NetworkCancellable {
        let task = session.dataTask(with: request) { data, response, error in
            // 1. Transport error: no usable response
            if let error {
                completion(.failure(Self.mapTransportError(error)))
                return
            }

            // 2. Must be an HTTP response
            guard let httpResponse = response as? HTTPURLResponse else {
                completion(.failure(.invalidResponse))
                return
            }

            // 3. Status code outside 200-299 is a failure
            guard (200...299).contains(httpResponse.statusCode) else {
                completion(.failure(Self.mapHTTPError(statusCode: httpResponse.statusCode)))
                return
            }

            // 4. Success
            completion(.success((data ?? Data(), httpResponse)))
        }
        task.resume()
        return task
    }
}

extension NetworkExecutor {

    private static func mapTransportError(_ error: Error) -> NetworkError {
        guard let urlError = error as? URLError else {
            return .transportError(error)
        }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost: return .noInternet
        case .timedOut:               return .timeout
        case .cancelled:              return .cancelled
        default:                      return .transportError(urlError)
        }
    }

    private static func mapHTTPError(statusCode: Int) -> NetworkError {
        switch statusCode {
        case 400:       return .badRequest(statusCode: statusCode)
        case 401:       return .unauthorized
        case 500...599: return .serverError(statusCode: statusCode)
        default:        return .httpError(statusCode: statusCode)
        }
    }
}
