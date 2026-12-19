//
//  File.swift
//  NetworkLayer
//
//  Created by Alex.personal on 3/10/24.
//

import Foundation
import NLCore

public protocol RequestProviderProtocol {
    func execute<T: Decodable>(endpoint: NetworkLayerEndpoint) async throws -> T
    static var basic: RequestProviderProtocol { get }
}

public final class RequestProvider: RequestProviderProtocol {
    private let networkLayer: NetworkLayerProtocol
    private let requestInterceptorAdapter: RequestInterceptorAdapterProtocol
    private let decoder: NetworkLayerDecoder
    private let logger: NetworkLayerLogger?
    public static let basic: RequestProviderProtocol = RequestProvider(
        networkLayer: NetworkLayer(),
        requestInterceptorAdapter: RequestInterceptorAdapter(
            interceptors: []
        ),
        logger: nil
    )

    public init(
        networkLayer: NetworkLayerProtocol,
        requestInterceptorAdapter: RequestInterceptorAdapterProtocol,
        decoder: NetworkLayerDecoder = JSONDecoder(),
        logger: NetworkLayerLogger?
    ) {
        self.networkLayer = networkLayer
        self.requestInterceptorAdapter = requestInterceptorAdapter
        self.decoder = decoder
        self.logger = logger
    }

    public func execute<T: Decodable>(endpoint: NetworkLayerEndpoint) async throws -> T {
        do {
            let request = try await requestInterceptorAdapter.adapt(endpoint: endpoint)
            let result = try await send(request)
            let process = try await requestInterceptorAdapter.process(result, for: endpoint)
            switch process.result {
            case .success:
                return try decode(process.data)
            case .failure(let error):
                throw error
            }
        } catch {
            log(error)
            throw error
        }
    }

    // MARK: - Helpers

    /// Executes the request and turns connection failures into a `.failure` response, so that
    /// interceptors can process them like any other error. Cancellation is still thrown.
    private func send(_ request: URLRequest) async throws -> NetworkResponse {
        var result: NetworkResponse
        do {
            result = try await networkLayer.execute(request: request)
        } catch NetworkError.transport(let error) where error.code != .cancelled {
            result = NetworkResponse(data: Data(), response: nil, result: .failure(.transport(error)))
        }
        result.request = request
        return result
    }

    /// Returns the body untouched when the caller asks for `Data`; decodes it otherwise.
    private func decode<T: Decodable>(_ data: Data) throws -> T {
        if T.self == Data.self, let raw = data as? T {
            return raw
        }
        return try decoder.attemptDecode(type: T.self, from: data)
    }

    private func log(_ error: Error) {
        let subsystem: NetworkLayerLoggingSubsystem
        if case NetworkLayerError.decodingFailed(let underlying, _) = error {
            subsystem = .decoding(underlying)
        } else {
            subsystem = .network(error)
        }
        logger?.log(logMetadata: NetworkLayerLogMetadata(logLevel: .error, subsystem: subsystem))
    }
}
