//
//  SequenceNetworkLayer.swift
//  NetworkLayer
//
import Foundation
import NLCore

/// Answers each call with the next result and records the requests it receives.
actor SequenceNetworkLayer: NetworkLayerProtocol {
    private var results: [Result<NetworkResponse, NetworkError>]
    private(set) var requests: [URLRequest] = []

    init(_ results: [Result<NetworkResponse, NetworkError>]) {
        self.results = results
    }

    func execute(request: URLRequest) async throws -> NetworkResponse {
        requests.append(request)
        return try results.removeFirst().get()
    }
}
