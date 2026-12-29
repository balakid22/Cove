import Foundation
import Testing
@testable import Cove

// Feed URLSession fixed chunks locally. No request leaves the test process.
private final class UpdateProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url else { return }
        let path = url.lastPathComponent
        let response = HTTPURLResponse(url: path == "unexpected" ? URL(string: "https://example.org")! : url,
                                       statusCode: Int(path) ?? 200, httpVersion: "HTTP/1.1",
                                       headerFields: path == "large" ? ["Content-Length": "100"] :
                                        ["Content-Type": path == "cover" ? "image/jpeg" : "text/html"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if path == "stall" { return }
        client?.urlProtocol(self, didLoad: Data([1,2]))
        client?.urlProtocol(self, didLoad: Data([3,4]))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private func fixtureSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [UpdateProtocol.self]
    return URLSession(configuration: config)
}

@Test func updateChunksRespectLimitsAndStatus() async throws {
    let session = fixtureSession()
    defer { session.invalidateAndCancel() }
    func get(_ path: String, limit: Int = 4) async throws -> Data {
        try await GitHubUpdates.fetch(CoveRelease.releases.appending(path: path), limit: limit, using: session)
    }
    let bytes = try await get("chunks")
    #expect(bytes == Data([1,2,3,4]))
    await #expect(throws: UpdateError.invalid) { try await get("chunks", limit: 3) }
    await #expect(throws: UpdateError.download) { try await get("large") }
    await #expect(throws: UpdateError.download) { try await get("unexpected") }
    await #expect(throws: UpdateError.download) { try await get("404") }
    await #expect(throws: UpdateError.rateLimit) { try await get("403") }
    await #expect(throws: UpdateError.rateLimit) { try await get("429") }
}

@Test func artworkRequiresImageAndHonorsStreamingLimit() async throws {
    let session = fixtureSession()
    defer { session.invalidateAndCancel() }
    func get(_ path: String, limit: Int = 4) async throws -> Data {
        let url = URL(string: "https://i.scdn.co/image/")!.appending(path: path)
        return try await BoundedDownload.fetch(URLRequest(url: url), using: session, limit: limit,
                                               imageOnly: true, allowed: Artwork.accepts)
    }
    #expect(try await get("cover") == Data([1,2,3,4]))
    await #expect(throws: BoundedDownload.Failure.self) { try await get("cover", limit: 3) }
    await #expect(throws: BoundedDownload.Failure.self) { try await get("page") }
    await #expect(throws: BoundedDownload.Failure.self) { try await get("unexpected") }
}

@Test(.timeLimit(.minutes(1))) func cancelStalledUpdateStream() async throws {
    let session = fixtureSession()
    defer { session.invalidateAndCancel() }
    let task = Task {
        try await GitHubUpdates.fetch(CoveRelease.releases.appending(path: "stall"), limit: 4, using: session)
    }
    try await Task.sleep(for: .milliseconds(50))
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
}
