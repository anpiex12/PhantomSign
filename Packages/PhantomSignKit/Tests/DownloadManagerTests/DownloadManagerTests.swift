// SPDX-License-Identifier: GPL-2.0-or-later

@testable import DownloadManager
import XCTest

final class DownloadURLValidatorTests: XCTestCase {
    func testAcceptsHTTPS() throws {
        let url = try DownloadURLValidator.validate("  https://example.org/files/app.apk?token=1  ")
        XCTAssertEqual(url.host, "example.org")
        XCTAssertEqual(DownloadURLValidator.displayString(for: url), "https://example.org/files/app.apk")
    }

    func testRejections() {
        let cases: [(String, DownloadURLError)] = [
            ("", .empty),
            ("   ", .empty),
            ("http://example.org/a.apk", .notHTTPS),
            ("ftp://example.org/a.apk", .notHTTPS),
            ("file:///etc/passwd", .notHTTPS),
            ("https://user:secret@example.org/a.apk", .containsCredentials),
            ("https:///a.apk", .missingHost),
            ("example.org/a.apk", .invalid),
            ("https://exa mple.org/a.apk", .invalid),
            ("https://example.org/" + String(repeating: "a", count: 5000), .tooLong),
        ]
        for (input, expected) in cases {
            XCTAssertThrowsError(try DownloadURLValidator.validate(input), input) { error in
                XCTAssertEqual(error as? DownloadURLError, expected, input)
            }
        }
    }
}

final class DownloadHistoryStoreTests: XCTestCase {
    private var file: URL!

    override func setUp() {
        file = FileManager.default.temporaryDirectory.appendingPathComponent("PSHistory-\(UUID().uuidString).json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: file)
    }

    func testRunningDownloadsBecomeInterruptedAfterRelaunch() async {
        let store = DownloadHistoryStore(fileURL: file)
        await store.upsert(DownloadRecord(url: "https://example.org/a.apk"))
        await store.upsert(DownloadRecord(url: "https://example.org/b.apk"))

        let relaunched = DownloadHistoryStore(fileURL: file)
        let records = await relaunched.all()
        XCTAssertEqual(records.count, 2)
        XCTAssertTrue(records.allSatisfy { $0.status == .interrupted })
        XCTAssertNotNil(records.first?.errorMessage)
    }

    func testClearKeepsActiveDownloads() async {
        let store = DownloadHistoryStore(fileURL: file)
        var finished = DownloadRecord(url: "https://example.org/a.apk")
        finished.status = .failed
        await store.upsert(finished)
        await store.upsert(DownloadRecord(url: "https://example.org/b.apk"))
        await store.clearFinished()
        let remaining = await store.all()
        XCTAssertEqual(remaining.map(\.status), [.downloading])
    }

    func testHistoryIsCapped() async {
        let store = DownloadHistoryStore(fileURL: file)
        for index in 0..<(DownloadHistoryStore.maxEntries + 5) {
            var record = DownloadRecord(url: "https://example.org/\(index).apk")
            record.status = .completed
            await store.upsert(record)
        }
        let count = await store.all().count
        XCTAssertEqual(count, DownloadHistoryStore.maxEntries)
    }
}

// MARK: - Engine with a mocked network (no real requests are made)

final class MockURLProtocol: URLProtocol {
    struct Response {
        var status: Int
        var body: Data
        var headers: [String: String] = [:]
        var redirectTo: URL?
    }

    // Only touched from the test thread before a download starts.
    static var responses: [String: Response] = [:]

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let response = Self.responses[url.absoluteString] else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        if let target = response.redirectTo {
            let redirect = HTTPURLResponse(url: url, statusCode: 302, httpVersion: "HTTP/1.1",
                                           headerFields: ["Location": target.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: redirect)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        var headers = response.headers
        headers["Content-Length"] = String(response.body.count)
        let http = HTTPURLResponse(url: url, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class DownloadEngineTests: XCTestCase {
    private var staging: URL!

    override func setUp() {
        staging = FileManager.default.temporaryDirectory.appendingPathComponent("PSStaging-\(UUID().uuidString)")
        MockURLProtocol.responses = [:]
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: staging)
    }

    private func run(_ url: String, maxBytes: Int64 = 1_000_000) -> Result<DownloadedFile, DownloadError>? {
        let configuration = DownloadEngine.makeConfiguration()
        configuration.protocolClasses = [MockURLProtocol.self]
        let finished = expectation(description: "finished")
        let box = ResultBox()
        let engine = DownloadEngine(stagingDirectory: staging, configuration: configuration) { event in
            if case .finished(_, let result) = event {
                box.set(result)
                finished.fulfill()
            }
        }
        engine.start(id: UUID(), url: URL(string: url)!, allowsCellular: true, maxBytes: maxBytes)
        wait(for: [finished], timeout: 10)
        engine.invalidate()
        return box.get()
    }

    func testSuccessfulDownloadLandsInStaging() throws {
        let body = Data(repeating: 0x41, count: 4_096)
        MockURLProtocol.responses["https://example.org/app.apk"] = .init(status: 200, body: body)
        let result = try XCTUnwrap(run("https://example.org/app.apk"))
        let file = try result.get()
        XCTAssertEqual(try Data(contentsOf: file.fileURL), body)
        XCTAssertEqual(file.suggestedFileName, "app.apk")
        XCTAssertTrue(file.fileURL.path.hasPrefix(staging.path))
    }

    func testHTTPErrorIsReported() throws {
        MockURLProtocol.responses["https://example.org/missing.apk"] = .init(status: 404, body: Data("nope".utf8))
        let result = try XCTUnwrap(run("https://example.org/missing.apk"))
        XCTAssertEqual(result.failureValue, .httpStatus(404))
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? []
        XCTAssertEqual(leftovers, [])
    }

    func testSizeLimitStopsDownload() throws {
        MockURLProtocol.responses["https://example.org/big.apk"] = .init(status: 200, body: Data(count: 10_000))
        let result = try XCTUnwrap(run("https://example.org/big.apk", maxBytes: 1_000))
        XCTAssertEqual(result.failureValue, .tooLarge(limit: 1_000))
    }

    func testInsecureRedirectIsBlocked() throws {
        MockURLProtocol.responses["https://example.org/redirect.apk"] =
            .init(status: 302, body: Data(), redirectTo: URL(string: "http://example.org/plain.apk"))
        MockURLProtocol.responses["http://example.org/plain.apk"] = .init(status: 200, body: Data("x".utf8))
        let result = try XCTUnwrap(run("https://example.org/redirect.apk"))
        XCTAssertEqual(result.failureValue, .insecureRedirect)
    }

    func testErrorMessagesAreReadable() {
        XCTAssertTrue(DownloadError.httpStatus(404).message.contains("404"))
        XCTAssertTrue(DownloadError.tooLarge(limit: 5 * 1_048_576).message.contains("5 MB"))
        XCTAssertEqual(DownloadEngine.suggestedName(response: nil, url: URL(string: "https://e.org/x/../a")), "a.apk")
        let url = URL(string: "https://e.org/files/app.apk")!
        let plain = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/plain"])
        XCTAssertEqual(DownloadEngine.suggestedName(response: plain, url: url), "app.apk")
        let named = HTTPURLResponse(url: URL(string: "https://e.org/get?id=1")!, statusCode: 200, httpVersion: nil,
                                    headerFields: ["Content-Disposition": "attachment; filename=\"Real App.apk\""])
        XCTAssertEqual(DownloadEngine.suggestedName(response: named, url: URL(string: "https://e.org/get?id=1")), "Real App.apk")
    }
}

private final class ResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Result<DownloadedFile, DownloadError>?
    func set(_ result: Result<DownloadedFile, DownloadError>) { lock.lock(); value = result; lock.unlock() }
    func get() -> Result<DownloadedFile, DownloadError>? { lock.lock(); defer { lock.unlock() }; return value }
}

private extension Result {
    var failureValue: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
