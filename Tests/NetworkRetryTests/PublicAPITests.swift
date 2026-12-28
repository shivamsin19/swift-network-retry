//
//  PublicAPITests.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import XCTest
// Deliberately not @testable: this file sees only what an app sees, so it
// stops compiling if something an app needs loses its `public`.
import NetworkRetry

final class PublicAPITests: XCTestCase {

    private struct Item: Decodable, Equatable { let id: Int }

    private struct ItemEndPoint: EndPoint {
        let baseUrl = URL(string: "https://example.test")!
        let path = "items/7"
        let method = HTTPMethod.get
        let headers = ["Accept": "application/json"]
        let body: Data? = nil
    }

    private final class CannedExecutor: NetworkExecuting {
        private final class Task: NetworkCancellable { func cancel() {} }

        func execute(
            request: URLRequest,
            completion: @escaping (Result<(Data, URLResponse), NetworkError>) -> Void
        ) -> NetworkCancellable {
            completion(.success((Data(#"{"id":7}"#.utf8), URLResponse())))
            return Task()
        }
    }

    func testAppCanConfigureAndPerformARequest() {
        let client = NetworkClient(
            requestBuilder: DefaultRequestBuilder(),
            executor: CannedExecutor(),
            decoder: JSONDecoder(),
            retryPolicy: RetryPolicy(maxRetries: 2, baseDelay: 0.1, maxDelay: 1)
        )
        let done = expectation(description: "completion")
        let handle: NetworkCancellable? = client.perform(ItemEndPoint(), responseType: Item.self) { result in
            XCTAssertEqual(try? result.get(), Item(id: 7))
            done.fulfill()
        }
        XCTAssertNotNil(handle)
        wait(for: [done], timeout: 2)
    }

    func testDefaultSetupIsAvailable() {
        _ = NetworkClient()
        _ = NetworkExecutor(session: .shared)
    }
}
