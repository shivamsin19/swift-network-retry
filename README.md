# NetworkRetry

A small Swift networking layer that retries failed requests safely.

I built it to learn what "just retry it" really involves: which errors are worth retrying, how long to wait, and how to avoid charging someone twice.

## Features

- **Retry count:** 3 retries by default, never more than 5
- **Retryable errors only:** timeouts, lost connections, 408, 429 and temporary 5xx errors
- **Exponential backoff with jitter:** waits grow up to a limit and are randomised
- **Cancellation:** one handle cancels the request or the wait before a retry
- **Idempotency:** a POST is retried only if it has an idempotency key
- **One callback:** called exactly once, on the main queue by default
- **Testable:** every dependency is a protocol, so tests need no network

## Requirements

iOS 15+ or macOS 12+

## Installation

In Xcode, choose **File > Add Package Dependencies** and enter:

```
https://github.com/shivamsin19/swift-network-retry.git
```

## Usage

Describe the endpoint:

```swift
import Foundation
import NetworkRetry

struct User: Decodable {
    let id: Int
    let name: String
}

struct UserEndPoint: EndPoint {
    let baseUrl = URL(string: "https://api.example.com")!
    let path = "users/1"
    let method = HTTPMethod.get
    let headers: [String: String] = [:]
    let body: Data? = nil
}
```

Make the request:

```swift
let client = NetworkClient()

let request = client.perform(UserEndPoint(), responseType: User.self) { result in
    switch result {
    case .success(let user): print(user.name)
    case .failure(let error): print(error.localizedDescription)
    }
}

request?.cancel() // for example, when the screen closes
```

Change the retry behaviour:

```swift
let client = NetworkClient(
    retryPolicy: RetryPolicy(maxRetries: 2, baseDelay: 1, maxDelay: 10)
)
```

## Architecture

```mermaid
flowchart TD
    App[App] --> Client[NetworkClient]
    Client --> Builder[RequestBuilder]
    Client --> Decoder[ResponseDecoding]
    Client --> Request[RetryableRequest]
    Request --> Policy[RetryPolicy]
    Request --> Executor[NetworkExecutor]
    Executor --> Session[URLSession]
```

| Type | Responsibility |
| --- | --- |
| `NetworkClient` | Entry point: builds, starts and decodes |
| `RetryableRequest` | Owns one call: its attempts, waits and callback |
| `RetryPolicy` | Decides whether to retry and how long to wait |
| `NetworkExecutor` | Makes exactly one HTTP attempt |

## Design decisions

**Why isn't every POST retried?** A POST that timed out may already have succeeded on the server. Repeating it could create a second payment. With an idempotency key, a server that supports it can recognise the duplicate.

**Why add jitter?** If thousands of devices fail together, they should not all retry at the same instant.

**Why a serial queue?** Responses, retries and cancellation can arrive on different threads. Running them on one queue prevents races and guarantees a single callback.

**Why capture `self` strongly?** A call must finish even if the caller ignores the cancel handle. The references are released when the call ends.

## Tests

```
swift test
```

## Limitations and next steps

- Honour the server's `Retry-After` header
- Add an `async/await` API
- Support query parameters in `EndPoint`
- Set a total time limit per call
