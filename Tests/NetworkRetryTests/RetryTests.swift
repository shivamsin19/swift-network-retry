//
//  File.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import XCTest
@testable import NetworkRetry

final class RetryTests: XCTestCase {

    // MARK: Retry count and retryable errors

    func testRecoversAfterTemporaryFailures() {
        let executor = FakeExecutor([.failure(.serverError(statusCode: 503)), .failure(.timeout), .ok])
        XCTAssertEqual(try perform(executor).get(), [1, 2])
        XCTAssertEqual(executor.requests.count, 3)
    }

    func testStopsAfterMaxRetries() {
        let executor = FakeExecutor([.failure(.serverError(statusCode: 503))])
        XCTAssertThrowsError(try perform(executor).get())
        XCTAssertEqual(executor.requests.count, 4, "1 original + 3 retries")
    }

    func testPermanentErrorsAreNotRetried() {
        let errors: [NetworkError] = [
            .badRequest(statusCode: 400), .unauthorized, .httpError(statusCode: 404), .invalidResponse
        ]
        for error in errors {
            let executor = FakeExecutor([.failure(error)])
            XCTAssertThrowsError(try perform(executor).get())
            XCTAssertEqual(executor.requests.count, 1, "\(error)")
        }
    }

    // MARK: Backoff and limits

    func testBackoffDoublesAndIsCapped() {
        let policy = RetryPolicy(baseDelay: 0.5, maxDelay: 2)
        for (attempt, ceiling) in [(1, 0.5), (2, 1.0), (3, 2.0), (4, 2.0)] {
            for _ in 0..<50 {
                XCTAssertTrue((ceiling / 2...ceiling).contains(policy.delay(forAttempt: attempt)))
            }
        }
    }

    func testMaxRetriesIsClamped() {
        XCTAssertEqual(RetryPolicy(maxRetries: 100).maxRetries, RetryPolicy.hardLimit)
        XCTAssertEqual(RetryPolicy(maxRetries: -1).maxRetries, 0)
    }

    // MARK: Cancellation

    func testCancelDuringBackoffStopsRetrying() {
        let executor = FakeExecutor([.failure(.timeout)])
        assertCancelled(executor, policy: RetryPolicy(baseDelay: 0.6))
        XCTAssertEqual(executor.requests.count, 1)
    }

    func testCancelDuringAttemptCancelsTheTask() {
        let executor = FakeExecutor([]) // never responds
        assertCancelled(executor, policy: RetryPolicy())
        XCTAssertEqual(executor.cancelCount, 1)
    }

    // MARK: Memory

    func testRequestSurvivesWithoutHandleAndIsReleasedWhenDone() {
        let done = expectation(description: "completion")
        weak var weakRequest: RetryableRequest?
        autoreleasepool {
            let request = RetryableRequest(
                request: URLRequest(url: TestEndPoint().baseUrl),
                executor: FakeExecutor([.failure(.timeout), .ok]),
                retryPolicy: RetryPolicy(baseDelay: 0.02)
            ) { _ in done.fulfill() }
            weakRequest = request
            request.start()
        }
        wait(for: [done], timeout: 2)
        let released = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in weakRequest == nil }, object: nil)
        wait(for: [released], timeout: 3)
    }

    // MARK: Idempotency

    func testPostWithoutKeyIsNotRetried() {
        let executor = FakeExecutor([.failure(.timeout), .ok])
        XCTAssertThrowsError(try perform(executor, TestEndPoint(method: .post)).get())
        XCTAssertEqual(executor.requests.count, 1)
    }

    func testPostRetriesReuseTheSameKey() {
        let executor = FakeExecutor([.failure(.timeout), .ok])
        let endpoint = TestEndPoint(method: .post, idempotencyKey: "order-1")
        XCTAssertNoThrow(try perform(executor, endpoint).get())
        XCTAssertEqual(
            executor.requests.map { $0.value(forHTTPHeaderField: "Idempotency-Key") },
            ["order-1", "order-1"])
    }

    // MARK: Executor

    func testExecutorMapsStatusCodesAndTransportErrors() {
        let cases: [(StubURLProtocol.Reply, String)] = [
            (.status(200), "success"),
            (.status(400), "badRequest(statusCode: 400)"),
            (.status(401), "unauthorized"),
            (.status(404), "httpError(statusCode: 404)"),
            (.status(503), "serverError(statusCode: 503)"),
            (.error(.notConnectedToInternet), "noInternet"),
            (.error(.timedOut), "timeout")
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let executor = NetworkExecutor(session: URLSession(configuration: configuration))

        for (reply, expected) in cases {
            StubURLProtocol.reply = reply
            let done = expectation(description: expected)
            _ = executor.execute(request: URLRequest(url: TestEndPoint().baseUrl)) { result in
                switch result {
                case .success: XCTAssertEqual("success", expected)
                case .failure(let error): XCTAssertEqual("\(error)", expected)
                }
                done.fulfill()
            }
            wait(for: [done], timeout: 2)
        }
    }

    // MARK: Helpers

    /// Runs one call and checks it calls back once, on the main thread.
    private func perform(
        _ executor: FakeExecutor,
        _ endpoint: TestEndPoint = TestEndPoint()
    ) -> Result<[Int], Error> {
        let client = NetworkClient(executor: executor, retryPolicy: RetryPolicy(baseDelay: 0.02))
        let done = expectation(description: "completion")
        done.assertForOverFulfill = true
        var output: Result<[Int], Error> = .failure(NetworkError.invalidResponse)
        client.perform(endpoint, responseType: [Int].self) { result in
            XCTAssertTrue(Thread.isMainThread)
            output = result
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
        return output
    }

    private func assertCancelled(_ executor: FakeExecutor, policy: RetryPolicy) {
        let client = NetworkClient(executor: executor, retryPolicy: policy)
        var results: [Result<[Int], Error>] = []
        let handle = client.perform(TestEndPoint(), responseType: [Int].self) { results.append($0) }
        pause(0.1)
        handle?.cancel()
        handle?.cancel()
        pause(0.8) // longer than the backoff, so a leaked retry would show up
        XCTAssertEqual(results.count, 1)
        guard case .failure(NetworkError.cancelled)? = results.first else {
            return XCTFail("Expected .cancelled, got \(results)")
        }
    }

    private func pause(_ seconds: TimeInterval) {
        let elapsed = expectation(description: "pause")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { elapsed.fulfill() }
        wait(for: [elapsed], timeout: seconds + 2)
    }
}

// MARK: - Test doubles

private struct TestEndPoint: EndPoint {
    var baseUrl = URL(string: "https://example.test")!
    var path = "items"
    var method = HTTPMethod.get
    var headers: [String: String] = [:]
    var body: Data?
    var idempotencyKey: String?
}

/// Replays scripted results, repeating the last one. An empty script never responds.
private final class FakeExecutor: NetworkExecuting {

    enum Reply {
        case ok
        case failure(NetworkError)
    }

    private final class Task: NetworkCancellable {
        let onCancel: () -> Void
        init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }
        func cancel() { onCancel() }
    }

    private let script: [Reply]
    private(set) var requests: [URLRequest] = []
    private(set) var cancelCount = 0

    init(_ script: [Reply]) { self.script = script }

    func execute(
        request: URLRequest,
        completion: @escaping (Result<(Data, URLResponse), NetworkError>) -> Void
    ) -> NetworkCancellable {
        requests.append(request)
        if !script.isEmpty {
            switch script[min(requests.count, script.count) - 1] {
            case .ok: completion(.success((Data("[1,2]".utf8), URLResponse())))
            case .failure(let error): completion(.failure(error))
            }
        }
        return Task { self.cancelCount += 1 }
    }
}

private final class StubURLProtocol: URLProtocol {

    enum Reply {
        case status(Int)
        case error(URLError.Code)
    }

    nonisolated(unsafe) static var reply = Reply.status(200)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        switch Self.reply {
        case .status(let code):
            let response = HTTPURLResponse(
                url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        case .error(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }
}
