import XCTest
@testable import Vibeduck

/// Covers the one-click report: the guard that keeps the app on the mail path when
/// no endpoint is set, and the one POST that carries the report when one is.
///
/// Every request goes through `StubURLProtocol`, so no test reaches the network. The
/// endpoint is handed in, so only the one test that checks the shipped form id reads
/// `ReportEndpoint`.
final class ReportUploaderTests: XCTestCase {
    /// The endpoint the tests pretend is configured. It is handed in rather than
    /// read from `ReportEndpoint`, so no test depends on the shipped form id.
    private let endpoint = URL(string: "https://example.test/report")!

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - No endpoint

    /// With no endpoint the app has to stay on the mail path: no request at all,
    /// and the caller is told why.
    @MainActor
    func testNoEndpointSendsNothing() async {
        StubURLProtocol.answer = .success((status: 200, body: Data()))

        let outcome = await ReportUploader.upload(title: "Build failed",
                                                  whatHappened: "",
                                                  entries: [],
                                                  endpoint: nil,
                                                  session: StubURLProtocol.session())

        XCTAssertEqual(outcome, .notConfigured)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty,
                      "a request was made with no endpoint set")
    }

    /// The build ships with the form endpoint filled in, so the app posts instead of
    /// falling back to mail. The host and the path are pinned, so a typo in the form
    /// id fails here rather than in a user's report.
    func testEndpointIsConfigured() throws {
        XCTAssertTrue(ReportEndpoint.isConfigured)

        let url = try XCTUnwrap(ReportEndpoint.url)
        XCTAssertEqual(url.host, "formspree.io")
        XCTAssertEqual(url.path, "/f/moedaylg")
    }

    /// A report carries the user's extension names and a log, so a plain `http`
    /// endpoint is not a configured endpoint. ATS would refuse the post anyway, but
    /// that is ATS protecting the user, not this code.
    func testPlainHTTPEndpointIsNotConfigured() {
        XCTAssertNil(ReportEndpoint.url(from: "http://formspree.io/f/moedaylg"))
        XCTAssertNil(ReportEndpoint.url(from: "HTTP://formspree.io/f/moedaylg"))
        XCTAssertNil(ReportEndpoint.url(from: "formspree.io/f/moedaylg"))
        XCTAssertNil(ReportEndpoint.url(from: ""))
        XCTAssertNotNil(ReportEndpoint.url(from: "https://formspree.io/f/moedaylg"))
    }

    // MARK: - The request

    /// A 2xx is the only success, and the body carries all seven fields with the
    /// whole diagnostics report in it.
    @MainActor
    func testSuccessSendsEveryField() async throws {
        StubURLProtocol.answer = .success((status: 200, body: Data()))

        let outcome = await ReportUploader.upload(title: "Build failed",
                                                  whatHappened: "It stopped at signing.",
                                                  entries: [stat()],
                                                  endpoint: endpoint,
                                                  session: StubURLProtocol.session())

        XCTAssertEqual(outcome, .sent)

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.url?.absoluteString, "https://example.test/report")

        let body = try XCTUnwrap(StubURLProtocol.bodies.first)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(Set(json.keys),
                       ["title", "whatHappened", "report", "appVersion", "macOS",
                        "engineVersion", "stats"])
        XCTAssertEqual(json["title"], "Build failed")
        XCTAssertEqual(json["whatHappened"], "It stopped at signing.")
        XCTAssertEqual(json["engineVersion"], NativeEngine.version ?? "unknown")
        XCTAssertEqual(json["macOS"], StatsEnvironment.macOS)

        let report = try XCTUnwrap(json["report"])
        XCTAssertFalse(report.isEmpty)
        XCTAssertTrue(report.contains("Agent Duck Diagnostics"), report)
        XCTAssertTrue(report.contains("Log ("), report)

        let stats = try XCTUnwrap(json["stats"])
        XCTAssertTrue(stats.contains("schemaVersion"), stats)
        XCTAssertTrue(stats.contains("eifflpmocdbdmepbjaopkkhbfmdgijcc"), stats)
    }

    /// The title is the most visible part of the report and a failure summary can
    /// carry an absolute path, so it gets the same redaction as the mail subject.
    func testTitleIsRedacted() {
        let body = ReportUploader.payload(title: "Failed at /Users/duc/Desktop/Ext",
                                          whatHappened: "",
                                          entries: [],
                                          report: "report")

        XCTAssertEqual(body["title"], "Failed at <path>")
    }

    /// A form endpoint that rejects the body answers 4xx or 5xx, and the report
    /// never reached the inbox. Calling that sent would be a lie.
    @MainActor
    func testServerErrorFails() async {
        StubURLProtocol.answer = .success((status: 500, body: Data()))

        let outcome = await ReportUploader.upload(title: "Build failed",
                                                  whatHappened: "",
                                                  entries: [],
                                                  endpoint: endpoint,
                                                  session: StubURLProtocol.session())

        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(StubURLProtocol.requests.count, 1, "a failed send must not be retried")
    }

    @MainActor
    func testRejectedBodyFails() async {
        StubURLProtocol.answer = .success((status: 422, body: Data()))

        let outcome = await ReportUploader.upload(title: "Build failed",
                                                  whatHappened: "",
                                                  entries: [],
                                                  endpoint: endpoint,
                                                  session: StubURLProtocol.session())

        XCTAssertEqual(outcome, .failed)
    }

    // MARK: - No answer

    /// A timeout is a failure, not a send: the user is told, and the mail path stays
    /// reachable.
    @MainActor
    func testTimeoutFails() async {
        StubURLProtocol.answer = .failure(URLError(.timedOut))

        let outcome = await ReportUploader.upload(title: "Build failed",
                                                  whatHappened: "",
                                                  entries: [],
                                                  endpoint: endpoint,
                                                  session: StubURLProtocol.session())

        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(StubURLProtocol.requests.count, 1, "a timed-out send must not be retried")
    }

    /// A Mac with no network is the same outcome: nothing was sent, and the user is
    /// told rather than left with a button that did nothing.
    @MainActor
    func testOfflineFails() async {
        StubURLProtocol.answer = .failure(URLError(.notConnectedToInternet))

        let outcome = await ReportUploader.upload(title: "Build failed",
                                                  whatHappened: "",
                                                  entries: [],
                                                  endpoint: endpoint,
                                                  session: StubURLProtocol.session())

        XCTAssertEqual(outcome, .failed)
    }

    // MARK: - Helpers

    private func stat() -> ConversionStat {
        ConversionStat(day: "2026-11-10",
                       appVersion: "2.0.10-beta",
                       build: "2.0.10",
                       macOS: "26.1",
                       arch: "arm64",
                       engineVersion: "1.18.0",
                       outcome: .failed,
                       failureKind: "build_failed",
                       compatibility: nil,
                       chromeId: "eifflpmocdbdmepbjaopkkhbfmdgijcc",
                       extensionVersion: "4.7.1",
                       source: .store,
                       adHoc: false,
                       debug: false,
                       seconds: 12)
    }
}

/// Answers a request from a stored result and records what it was asked, so a test
/// drives the upload without a network.
///
/// `URLSession` hands a `URLProtocol` the body as a stream rather than as
/// `httpBody`, so the body is read out here and kept beside the request.
final class StubURLProtocol: URLProtocol {
    /// What the next request gets. A `.failure` stands in for a timeout or a Mac
    /// that is offline.
    static var answer: Result<(status: Int, body: Data), Error> = .success((status: 200, body: Data()))
    /// Every request the stub was handed, in order.
    static var requests: [URLRequest] = []
    /// The body of each request, in the same order.
    static var bodies: [Data] = []

    static func reset() {
        answer = .success((status: 200, body: Data()))
        requests = []
        bodies = []
    }

    /// A session that routes every request through this stub.
    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        StubURLProtocol.requests.append(request)
        StubURLProtocol.bodies.append(body(of: request))

        switch StubURLProtocol.answer {
        case .success(let reply):
            let response = HTTPURLResponse(url: request.url ?? URL(string: "https://example.test")!,
                                           statusCode: reply.status,
                                           httpVersion: "HTTP/1.1",
                                           headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: reply.body)
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    /// The request body, read out of the stream `URLSession` replaced it with.
    private func body(of request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }

        var data = Data()
        let size = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: size)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }
}
