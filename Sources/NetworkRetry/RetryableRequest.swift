//
//  RetryableRequest.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import Foundation

/// Owns one logical call: its attempts, the delay between them and its completion.
///
/// All mutable state is touched only on `queue`, so retry, cancel and finish
/// cannot race, and the completion runs exactly once.
final class RetryableRequest: NetworkCancellable {

    typealias Output = Result<(Data, URLResponse), NetworkError>

    private let request: URLRequest
    private let executor: NetworkExecuting
    private let retryPolicy: RetryPolicyProviding
    private let queue = DispatchQueue(label: "NetworkRetry.RetryableRequest")

    // Accessed only on `queue`. A nil completion means the call has finished.
    private var completion: ((Output) -> Void)?
    private var currentTask: NetworkCancellable?
    private var pendingRetry: DispatchWorkItem?

    init(
        request: URLRequest,
        executor: NetworkExecuting,
        retryPolicy: RetryPolicyProviding,
        completion: @escaping (Output) -> Void
    ) {
        self.request = request
        self.executor = executor
        self.retryPolicy = retryPolicy
        self.completion = completion
    }

    // The closures below capture `self` strongly on purpose: the call must stay
    // alive even if the caller ignores the handle. `finish` ends the cycle.

    func start() {
        queue.async { self.run(attempt: 1) }
    }

    func cancel() {
        queue.async {
            self.currentTask?.cancel()
            self.pendingRetry?.cancel()
            self.finish(with: .failure(.cancelled))
        }
    }

    private func run(attempt: Int) {
        guard completion != nil else { return }
        pendingRetry = nil
        currentTask = executor.execute(request: request) { result in
            self.queue.async { self.handle(result, attempt: attempt) }
        }
    }

    private func handle(_ result: Output, attempt: Int) {
        guard completion != nil else { return }
        currentTask = nil

        guard case .failure(let error) = result,
              retryPolicy.shouldRetry(error: error, request: request, attempt: attempt)
        else {
            finish(with: result)
            return
        }

        let retry = DispatchWorkItem { self.run(attempt: attempt + 1) }
        pendingRetry = retry
        queue.asyncAfter(
            deadline: .now() + retryPolicy.delay(forAttempt: attempt),
            execute: retry
        )
    }

    private func finish(with result: Output) {
        let completion = self.completion
        self.completion = nil
        currentTask = nil
        pendingRetry = nil
        completion?(result)
    }
}
