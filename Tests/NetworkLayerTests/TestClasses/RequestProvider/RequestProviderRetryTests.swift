//
//  RequestProviderRetryTests.swift
//  NetworkLayer
//
import Foundation
import NetworkLayer
import NLCore
import Testing

@Suite("RequestProvider with RetryInterceptor")
struct RequestProviderRetryTests {
    private let body = Data("ok".utf8)

    @Test("a retry keeps the headers added by other interceptors")
    func retryKeepsAdaptedHeaders() async throws {
        let network = SequenceNetworkLayer([.success(try httpFailure(503)), .success(.asMock(data: body))])

        let result: Data = try await makeSUT(network).execute(endpoint: MockEndpoint())

        let headers = await network.requests.map { $0.value(forHTTPHeaderField: "Authorization") }
        #expect(result == body)
        #expect(headers == ["Bearer token", "Bearer token"])
    }

    @Test("headers survive an interceptor that returns a new response before the retry")
    func retryKeepsHeadersWhenResponseIsRebuilt() async throws {
        let network = SequenceNetworkLayer([.success(try httpFailure(503)), .success(.asMock(data: body))])

        let _: Data = try await makeSUT(network, extra: [RebuildingInterceptor()]).execute(endpoint: MockEndpoint())

        #expect(await network.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer token")
    }

    @Test("a connection failure on the first request is retried")
    func connectionFailureIsRetried() async throws {
        let network = SequenceNetworkLayer([
            .failure(.transport(URLError(.timedOut))),
            .success(.asMock(data: body))
        ])

        let result: Data = try await makeSUT(network).execute(endpoint: MockEndpoint())

        #expect(result == body)
        #expect(await network.requests.count == 2)
    }

    @Test("the connection error is thrown when every retry fails")
    func connectionFailureIsThrownAfterLastRetry() async throws {
        let network = SequenceNetworkLayer(Array(repeating: .failure(.transport(URLError(.timedOut))), count: 4))

        await expectTransportError(.timedOut, from: makeSUT(network))

        #expect(await network.requests.count == 4)
    }

    @Test("cancellation is not retried")
    func cancellationIsNotRetried() async throws {
        let network = SequenceNetworkLayer([.failure(.transport(URLError(.cancelled)))])

        await expectTransportError(.cancelled, from: makeSUT(network))

        #expect(await network.requests.count == 1)
    }

    // MARK: - Helpers

    private func expectTransportError(_ code: URLError.Code, from sut: RequestProvider) async {
        do {
            let _: Data = try await sut.execute(endpoint: MockEndpoint())
            Issue.record("Expected an error")
        } catch NetworkError.transport(let error) {
            #expect(error.code == code)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    private func makeSUT(
        _ network: SequenceNetworkLayer,
        extra: [RequestInterceptor] = []
    ) -> RequestProvider {
        let retry = RetryInterceptor(
            networkLayer: network,
            config: .asMock(maxAttempts: 3, baseDelay: .milliseconds(1))
        )
        return RequestProvider(
            networkLayer: network,
            requestInterceptorAdapter: RequestInterceptorAdapter(
                interceptors: [AuthInterceptor(), retry] + extra
            ),
            logger: nil
        )
    }

    private func httpFailure(_ statusCode: Int) throws -> NetworkResponse {
        let url = try #require(URL(string: "https://example.com"))
        let response = try #require(
            HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)
        )
        return .asMock(response: response, result: .failure(.http(data: Data(), response: response)))
    }
}

private struct AuthInterceptor: RequestInterceptor {
    func adapt(
        chain: RequestChainProtocol,
        _ request: URLRequest,
        for endpoint: any NetworkLayerEndpoint
    ) async throws -> URLRequest {
        var request = request
        request.setValue("Bearer token", forHTTPHeaderField: "Authorization")
        return try await chain.proceed(request, for: endpoint)
    }
}

private struct RebuildingInterceptor: RequestInterceptor {
    func process(_ result: NetworkResponse, for endpoint: NetworkLayerEndpoint) async throws -> NetworkResponse {
        NetworkResponse(
            data: result.data,
            response: result.response,
            result: result.result,
            statusCode: result.statusCode
        )
    }
}
