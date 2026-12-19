//
//  Test.swift
//  NetworkLayer
//
//  Created by Alex.personal on 6/7/25.
//

import Foundation
@testable import NetworkLayer
import NLCore
import Testing

struct RetryInterceptorTests {

    @Test(
        "Test_process_with_200StatusCode_shouldNotRetry"
    ) func test_shouldNotRetryVariants() async throws {
        let nlMock = MockNetworkLayerCore()
        let data = Data("Test data".utf8)
        let statusCode = 200
        let url = try #require(URL(string: "https://example.com"))
        let httpResponse = try #require(HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: nil,
            headerFields: nil
        ))
        let response = NetworkResponse.asMock(
            result: .failure(
                NetworkError.http(
                    data: data,
                    response: httpResponse
                )
            )
        )

        let mockEndpoint = MockEndpoint()

        let sut = makeSUT(networkLayer: nlMock)

        try await _ = sut.process(response, for: mockEndpoint)
        #expect(await nlMock.executeCallCount == 0, "Should not retry \(statusCode) statusCode")
    }

    @Test(
        "Test_process_with_403StatusCode_shouldRetryOnce"
    ) func test_shouldRetryVariants() async throws {
        let nlMock = MockNetworkLayerCore()
        let data = Data("Test data".utf8)
        let statusCode = 403
        let url = try #require(URL(string: "https://example.com"))
        let httpResponse = try #require(HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: nil,
            headerFields: nil
        ))
        let response = NetworkResponse.asMock(
            result: .failure(
                NetworkError.http(
                    data: data,
                    response: httpResponse
                )
            ),
            statusCode: statusCode
        )

        let mockEndpoint = MockEndpoint()

        let config = RetryConfiguration.asMock(
            retryableStatusCodes: [statusCode]
        )

        let sut = makeSUT(config: config, networkLayer: nlMock)

        try await _ = sut.process(response, for: mockEndpoint)
        #expect(await nlMock.executeCallCount == 1, "Should retry \(statusCode) statusCode")
    }

    @Test(
        "Test_process_with_URLStatusCode_shouldRetryNTimes on error"
    ) func test_shouldRetryVariantsOnURLError() async throws {
        let nlMock = MockNetworkLayerCore()
        let maxAttempts = 4
        let statusCode = 403
        let response = NetworkResponse.asMock(
            result: .failure(.transport(URLError(.badServerResponse))),
            statusCode: statusCode
        )

        nlMock.error = NetworkError.transport(URLError(.badServerResponse))

        let mockEndpoint = MockEndpoint()

        let config = RetryConfiguration.asMock(
            maxAttempts: maxAttempts,
            retryableStatusCodes: [statusCode],
            retryableURLErrors: [.badServerResponse]

        )

        let sut = makeSUT(config: config, networkLayer: nlMock)
        do {
            try await _ = sut.process(response, for: mockEndpoint)
        } catch {
            #expect(await nlMock.executeCallCount == maxAttempts, "Should retry \(statusCode) statusCode for \(maxAttempts) times")
        }
    }

    @Test(
        "Test_process_with_URLStatusCode_shouldRetryForConfigMethod on error"
    ) func test_shouldRetryVariantsConfigMethodMatch() async throws {
        let nlMock = MockNetworkLayerCore()
        let maxAttempts = 3
        let statusCode = 403
        let response = NetworkResponse.asMock(
            result: .failure(.transport(URLError(.badServerResponse))),
            statusCode: statusCode
        )
        let method = URLRequestMethod.PUT

        let mockEndpoint = MockEndpoint(mockRequestMethodValue: method)

        let config = RetryConfiguration.asMock(
            maxAttempts: maxAttempts,
            retryableStatusCodes: [statusCode],
            retryableURLErrors: [.badServerResponse],
            retryableMethods: [method]

        )

        let sut = makeSUT(config: config, networkLayer: nlMock)
        do {
            try await _ = sut.process(response, for: mockEndpoint)
        } catch {
            #expect(
                await nlMock.executeCallCount == 1,
                "Should retry for \(method.rawValue) method once when error occurs"
            )
        }
    }

    @Test(
        "Test_process cancels when task is cancelled during retry"
    ) func test_cancel_on_retry() async throws {
        let nlMock = MockNetworkLayerCore()
        let maxAttempts = 3
        let statusCode = 403
        let response = NetworkResponse.asMock(
            result: .failure(.transport(URLError(.badServerResponse))),
            statusCode: statusCode
        )
        let method = URLRequestMethod.PUT

        let mockEndpoint = MockEndpoint(mockRequestMethodValue: method)

        let config = RetryConfiguration.asMock(
            maxAttempts: maxAttempts,
            baseDelay: .milliseconds(50),
            maxDelay: .seconds(0.5),
            retryableStatusCodes: [statusCode],
            retryableURLErrors: [.badServerResponse],
            retryableMethods: [.GET]

        )

        let sut = makeSUT(config: config, networkLayer: nlMock)

        let task = Task {
            try await _ = sut.process(response, for: mockEndpoint)
        }

        task.cancel()

        do {
            try await task.value
        } catch is CancellationError {
            #expect(true, "CancellationError was thrown as expected")
            #expect(
                await nlMock.executeCallCount == 0,
                "Should not retry when task is cancelled"
            )
        } catch {
            #expect(Bool(false), "CancellationError was expected but got: \(error)")
        }
    }

    @Test(
        "Test_process_with_URLStatusCode_shouldNotRetry when config method and endpoint method don't match"
    ) func test_shouldNotRetryVariantsConfigMethodDontMatch() async throws {
        let nlMock = MockNetworkLayerCore()
        let maxAttempts = 3
        let statusCode = 403
        let response = NetworkResponse.asMock(
            result: .failure(.transport(URLError(.badServerResponse))),
            statusCode: statusCode
        )
        let method = URLRequestMethod.PUT

        let mockEndpoint = MockEndpoint(mockRequestMethodValue: method)

        let config = RetryConfiguration.asMock(
            maxAttempts: maxAttempts,
            retryableStatusCodes: [statusCode],
            retryableURLErrors: [.badServerResponse],
            retryableMethods: [.GET]

        )

        let sut = makeSUT(config: config, networkLayer: nlMock)
        do {
            try await _ = sut.process(response, for: mockEndpoint)
        } catch {
            #expect(
                Bool(false), "Should Not retry for \(method.rawValue) method when error occurs"
            )
        }
    }

    @Test("Test_process_concurrentCalls_shouldBeIsolated", arguments: [1, 2, 3])
    func test_process_concurrentCalls_shouldBeIsolated(maxAttemps: Int) async throws {
        let concurrentCalls = 10
        let nlMock = MockNetworkLayerCore()
        nlMock.error = NetworkError.transport(URLError(.cannotConnectToHost))

        let config = RetryConfiguration.asMock(
            maxAttempts: maxAttemps,
            baseDelay: .milliseconds(10),
            jitter: .seconds(0),
            retryableURLErrors: [.cannotConnectToHost]
        )
        let sut = makeSUT(config: config, networkLayer: nlMock)

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<concurrentCalls {
                group.addTask {
                    let response = NetworkResponse.asMock(
                        result: .failure(NetworkError.transport(URLError(.cannotConnectToHost)))
                    )
                    let endpoint = MockEndpoint()
                    do {
                        _ = try await sut.process(response, for: endpoint)
                    } catch {}
                }
            }
            try await group.waitForAll()
        }

        let calls = await nlMock.executeCallCount
        print("[Alex]Calls", calls)
        #expect(
            calls == concurrentCalls * maxAttemps,
            "Each call should retry independently, expected \(concurrentCalls * maxAttemps) calls, got \(calls)"
        )
    }

    @Test(
        "Test_process_concurrentCancelOneTask_shouldNotAffectOthers",
        arguments: [1, 2, 3]
    )
    func test_process_concurrentCancelOneTask_shouldNotAffectOthers(maxAttempts: Int) async throws {

        let totalTasks = 6
        let cancelIndex = 2
        let nlMock = MockNetworkLayerCore()

        let config = RetryConfiguration.asMock(
            maxAttempts: maxAttempts,
            baseDelay: .milliseconds(20),
            maxDelay: .seconds(0.5),
            jitter: .seconds(0),
            retryableURLErrors: [.networkConnectionLost]
        )
        let sut = makeSUT(config: config, networkLayer: nlMock)

        var tasks: [Task<Void, Error>] = []
        for _ in 0..<totalTasks {
            let task = Task {
                let response = NetworkResponse.asMock(
                    result: .failure(NetworkError.transport(URLError(.networkConnectionLost)))
                )
                let endpoint = MockEndpoint()
                do {
                    _ = try await sut.process(response, for: endpoint)
                } catch is CancellationError {}
            }
            tasks.append(task)
        }

        tasks[cancelIndex].cancel()

        for task in tasks {
            _ = try? await task.value
        }

        let calls = await nlMock.executeCallCount
        #expect(
            calls == totalTasks - 1,
            """
            expected \(totalTasks - 1) calls, got \(calls).
            """
        )
    }

    @Test("retries up to maxAttempts while the server keeps answering with a retryable status")
    func test_process_whenServerKeepsFailing_shouldRetryUntilMaxAttempts() async throws {
        let maxAttempts = 3
        let statusCode = 503
        let failure = try makeHTTPFailure(statusCode: statusCode)
        let nlMock = MockNetworkLayerCore(response: failure)
        let config = RetryConfiguration.asMock(maxAttempts: maxAttempts, baseDelay: .milliseconds(1))
        let sut = makeSUT(config: config, networkLayer: nlMock)

        let result = try await sut.process(failure, for: MockEndpoint())

        #expect(await nlMock.executeCallCount == maxAttempts)
        #expect(result.statusCode == statusCode)
    }

    @Test("stops retrying when the status is no longer retryable")
    func test_process_whenStatusStopsBeingRetryable_shouldReturnLastResponse() async throws {
        let nlMock = MockNetworkLayerCore(response: try makeHTTPFailure(statusCode: 404))
        let config = RetryConfiguration.asMock(baseDelay: .milliseconds(1))
        let sut = makeSUT(config: config, networkLayer: nlMock)

        let result = try await sut.process(try makeHTTPFailure(statusCode: 503), for: MockEndpoint())

        #expect(await nlMock.executeCallCount == 1)
        #expect(result.statusCode == 404)
    }

    @Test("the default configuration retries only idempotent methods", arguments: [
        (URLRequestMethod.GET, 1), (.HEAD, 1), (.PUT, 1), (.DELETE, 1), (.POST, 0), (.PATCH, 0)
    ])
    func test_process_withDefaultConfig(method: URLRequestMethod, expectedRetries: Int) async throws {
        let nlMock = MockNetworkLayerCore()
        let endpoint = MockEndpoint(mockRequestMethodValue: method)

        _ = try await makeSUT(networkLayer: nlMock).process(try makeHTTPFailure(statusCode: 503), for: endpoint)

        #expect(await nlMock.executeCallCount == expectedRetries)
    }

    private func makeHTTPFailure(statusCode: Int) throws -> NetworkResponse {
        let url = try #require(URL(string: "https://example.com"))
        let response = try #require(
            HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)
        )
        return .asMock(response: response, result: .failure(.http(data: Data(), response: response)))
    }

    private func makeSUT(
        config: RetryConfiguration = RetryConfiguration.default,
        networkLayer: NetworkLayerProtocol = MockNetworkLayerCore()
    ) -> RetryInterceptor {
        RetryInterceptor(networkLayer: networkLayer, config: config)
    }

}
