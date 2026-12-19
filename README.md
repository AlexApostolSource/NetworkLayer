# NetworkLayer

A modular networking layer for Swift, built on `URLSession` and `async/await`. You describe endpoints as types, and interceptors handle cross-cutting work such as authentication and retries.

More documentation on [DeepWiki](https://deepwiki.com/AlexApostolSource/NetworkLayer).

## Features

- Endpoints as types, with defaults for host, scheme, timeout and headers.
- Typed decoding, or the raw body when you ask for `Data`.
- Interceptors that adapt requests and process responses.
- Retries with exponential back-off, jitter and configurable status codes.
- Injectable session, decoder and logger, so you can test without a network.
- `NLCore`, the low-level module, also available on its own.

## Requirements

- iOS 16 or macOS 14
- Swift 5.10 or later

## Installation

In Xcode, choose **File > Add Package Dependencies** and enter `https://github.com/AlexApostolSource/NetworkLayer.git`, or add it to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/AlexApostolSource/NetworkLayer.git", from: "3.1.1")
]
```

## Usage

Set the default host once, at launch and before the first request:

```swift
import Foundation
import NetworkLayer
import NLCore

NetworkLayerConfig.config(host: "api.example.com")
```

Describe an endpoint and execute it:

```swift
struct Order: Decodable {
    let id: Int
}

struct OrdersEndpoint: NetworkLayerEndpoint {
    let page: Int

    var path: String { "/v1/orders" }
    var method: URLRequestMethod { .GET }
    var queryItems: [URLQueryItem] { [URLQueryItem(name: "page", value: "\(page)")] }
}

let orders: [Order] = try await RequestProvider.basic.execute(endpoint: OrdersEndpoint(page: 1))
let raw: Data = try await RequestProvider.basic.execute(endpoint: OrdersEndpoint(page: 1))
```

`path` must start with `/`. Override `host`, `scheme`, `timeout` or `headers` in the endpoint when it needs something different.

### Interceptors

```swift
struct AuthInterceptor: RequestInterceptor {
    let token: String

    func adapt(
        chain: RequestChainProtocol,
        _ request: URLRequest,
        for endpoint: any NetworkLayerEndpoint
    ) async throws -> URLRequest {
        var request = request
        if endpoint.requiredAuth {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return try await chain.proceed(request, for: endpoint)
    }
}
```

Call `chain.proceed` to continue with the next interceptor. An interceptor that does not implement this method ends the chain, so put those last.

### Retries

```swift
let network = NetworkLayer()

let provider = RequestProvider(
    networkLayer: network,
    requestInterceptorAdapter: RequestInterceptorAdapter(
        interceptors: [AuthInterceptor(token: "token"), RetryInterceptor(networkLayer: network)]
    ),
    logger: nil
)
```

`RetryConfiguration.default` makes up to 3 retries for 408, 429 and 5xx responses. Pass your own configuration to change the attempts, delays, status codes or HTTP methods.

Connection failures such as a timeout are retried too, for the codes in `retryableURLErrors`. Every retry resends the same request, including the headers added by other interceptors.

Only idempotent methods are retried by default: `GET`, `HEAD`, `PUT` and `DELETE`. After a timeout the server may have already processed the request, so resending a `POST` or `PATCH` could duplicate it. If your API handles that safely, opt in:

```swift
var configuration = RetryConfiguration.default
configuration.retryableMethods += [.POST, .PATCH]

let retry = RetryInterceptor(networkLayer: network, config: configuration)
```

### Errors

- `NetworkError.http`: status outside 200–299, with the body and the response.
- `NetworkError.transport`: the request did not complete.
- `NetworkLayerError.decodingFailed`: the body did not match the expected type.

## Migrating from 2.x

- `NetworkResponse.response` is now `HTTPURLResponse?` instead of `URLResponse`. Remove your casts.
- `RequestProviderProtocol` requires a static `basic` property. Add it to your own conforming types.
- `RetryInterceptor` now retries HTTP errors up to `maxAttempts` (it stopped after one) and applies `exponentialFactor`.

## License

[MIT](LICENSE)
