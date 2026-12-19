//
//  RetryInterceptor.swift
//  NetworkLayer
//
//  Created by Alex.personal on 1/7/25.
//

import Foundation
import NLCore

public final actor RetryInterceptor: RequestInterceptor {
    private let config: RetryConfiguration
    private let networkLayer: NetworkLayerProtocol
    private var attempts: [UUID: Int] = [:]
    private let retryableMethods: [String]

    public init(networkLayer: NetworkLayerProtocol, config: RetryConfiguration = .default) {
        self.config = config
        self.networkLayer = networkLayer
        self.retryableMethods = config.retryableMethods
            .map({ $0.rawValue.lowercased() })
    }

    public func process(
        _ result: NetworkResponse,
        for endpoint: NetworkLayerEndpoint
    ) async throws -> NetworkResponse {
        let id = UUID()
        guard
            case .failure(let initialError) = result.result,
            let request = result.request ?? endpoint.asURLRequest,
            retryableMethods
                .contains(endpoint.method.rawValue.lowercased()),
            shouldRetry(
                error: initialError,
                urlKey: id,
                statusCode: result.statusCode)
        else { return result }

        defer { attempts.removeValue(forKey: id) }

        var lastResult = result
        var currentError = initialError
        var statusCode = result.statusCode

        while shouldRetry(
            error: currentError,
            urlKey: id,
            statusCode: statusCode) {
            attempts[id, default: 0] += 1

            guard let attempt = attempts[id] else {
                throw NetworkLayerError.cannotIdentifyRetryRequest(key: id)
            }
            let delay = jitter(attempt: attempt)

            try await Task.sleep(nanoseconds: delay)

            if Task.isCancelled { throw CancellationError() }

            do {
                // `NetworkLayer` returns non-2xx statuses as `.failure` instead of throwing,
                // so the result must be inspected before giving it back.
                let response = try await networkLayer.execute(request: request)
                guard case .failure(let error) = response.result else { return response }
                lastResult = response
                currentError = error
                statusCode = response.statusCode
            } catch let error as NetworkError {
                currentError = error
                statusCode = httpStatusCode(of: error)
            }
        }

        return lastResult
    }

    // MARK: - Helpers
    private func httpStatusCode(of error: NetworkError) -> Int? {
        guard case .http(_, let response) = error else { return nil }
        return response.statusCode
    }

    private func shouldRetry(error: Error, urlKey: UUID, statusCode: Int?) -> Bool {

        guard attempts[urlKey, default: 0] < config.maxAttempts else { return false }

        switch error {
        case (let networkError as NetworkError):
            switch networkError {
            case .transport(let urlError):
                return config.retryableURLErrors.contains(urlError.code)
            case .http:
                guard let statusCode = statusCode else { return false }
                return config.retryableStatusCodes.contains(statusCode)
            case .unknown:
                return false
            }
        case (let urlError as URLError):
            return config.retryableURLErrors.contains(urlError.code)
        default:
            return false
        }
    }

    private func jitter(attempt: Int) -> UInt64 {
        let base   = config.baseDelay.asDoubleValue      // base delay (e.g. 0.5 s)
        let delay  = base * pow(config.exponentialFactor, Double(attempt - 1)) // exponential back-off
        let jitter = config.jitter.asDoubleValue
        let random = Double.random(in: -jitter...jitter)
        let jittered = delay * (1 + random)
        let capped = min(jittered, config.maxDelay.asDoubleValue)
        return UInt64(capped * 1_000_000_000)
    }
}
