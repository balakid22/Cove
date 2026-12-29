import CryptoKit
import Foundation

struct CoveVersion: Comparable, Sendable, CustomStringConvertible {
    private let components: [Int]

    init?(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == 3, parts.count == 3, numbers.allSatisfy({ $0 >= 0 }),
              numbers.map(String.init).joined(separator: ".") == string else { return nil }
        components = numbers
    }

    var description: String { components.map(String.init).joined(separator: ".") }
    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }
}

enum UpdateError: String, LocalizedError {
    case unavailable = "GitHub didn’t return a usable release list. Try again later."
    case rateLimit = "GitHub limited update checks. Wait a while and try again."
    case download = "The update couldn’t be downloaded. Check your connection and try again."
    case invalid = "Cove couldn’t verify this download. The installed app is unchanged."
    case incompatible = "This update doesn’t match your Mac or Cove version."
    case location = "Move Cove to a writable Applications folder and reopen it to install updates."
    case busy = "Finish any transfers, save temporary attachments to Finder, then remove them from the shelf before updating."
    case unsaved = "Save your notes and finish any reminder changes before updating."
    case install = "Cove couldn’t install this update. Check available disk space and folder permissions."
    case relaunch = "The new app couldn’t start. Your previous version was restored."
    case recovery = "Cove couldn’t restore the prior version. Finder shows the saved copy. Keep it for recovery."

    var errorDescription: String? { rawValue }
}

struct CoveRelease: Sendable, Equatable {
    static let releases = URL(string: "https://github.com/balakid22/Cove/releases")!
    let version: CoveVersion
    let beta: Bool
    let imageSize: Int?
    let digest: String?
    var fileName: String { "Cove-\(version)-arm64.dmg" }
    var notes: URL { Self.releases.appending(path: "tag/v\(version)") }
    var image: URL { Self.releases.appending(path: "download/v\(version)/\(fileName)") }
    var signature: URL { image.appendingPathExtension("sig") }

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
        struct Asset: Decodable {
            let name: String
            let state: String
            let size: Int
            let digest: String?
        }
    }

    // Both public betas and stable releases are listed by this endpoint.
    // Only numeric Cove tags enter URLs. Never follow URLs supplied in release notes.
    static func newest(in data: Data, after installed: CoveVersion, includeBetas: Bool) throws -> CoveRelease? {
        guard let list = try? JSONDecoder().decode([Release].self, from: data) else { throw UpdateError.unavailable }
        let newer = list.compactMap { release -> CoveRelease? in
            guard !release.draft, includeBetas || !release.prerelease,
                  release.tag_name.hasPrefix("v"), let version = CoveVersion(String(release.tag_name.dropFirst())),
                  version > installed else { return nil }
            let name = "Cove-\(version)-arm64.dmg"
            let assets = release.assets.filter { $0.state == "uploaded" }
            let image = assets.first { $0.name == name && (1...GitHubUpdates.maxImageSize).contains($0.size) }
            let signed = assets.contains { $0.name == name + ".sig" && $0.size == 64 }
            return CoveRelease(version: version, beta: release.prerelease,
                               imageSize: signed ? image?.size : nil, digest: image?.digest)
        }
        return newer.max { $0.version < $1.version }
    }

    func verify(_ bytes: Data, signature: Data, publicKey: Data) throws {
        guard bytes.count == imageSize, signature.count == 64,
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey),
              key.isValidSignature(signature, for: bytes) else { throw UpdateError.invalid }
        if let digest {
            let hex = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            guard digest == "sha256:" + hex else { throw UpdateError.invalid }
        }
    }
}

private final class GitHubRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(GitHubUpdates.allowed(request.url) ? request : nil)
    }
}

enum GitHubUpdates {
    static let maxImageSize = 32 * 1024 * 1024
    static let feed = URL(string: "https://api.github.com/repos/balakid22/Cove/releases?per_page=100")!
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        return URLSession(configuration: config, delegate: GitHubRedirects(), delegateQueue: nil)
    }()

    static func allowed(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host,
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
        return ["api.github.com", "github.com", "release-assets.githubusercontent.com",
                "objects.githubusercontent.com"].contains(host)
    }

    static func fetch(_ url: URL, limit: Int) async throws -> Data {
        guard allowed(url) else { throw UpdateError.invalid }
        var request = URLRequest(url: url)
        request.setValue("Cove-Update-Check", forHTTPHeaderField: "User-Agent")
        let (stream, response) = try await session.bytes(for: request)
        defer { stream.task.cancel() }
        guard let http = response as? HTTPURLResponse, allowed(http.url) else { throw UpdateError.download }
        if http.statusCode == 403 || http.statusCode == 429 { throw UpdateError.rateLimit }
        guard http.statusCode == 200, response.expectedContentLength <= Int64(limit) else {
            throw UpdateError.download
        }
        var result = Data(capacity: max(0, Int(response.expectedContentLength)))
        for try await byte in stream {
            guard result.count < limit else { throw UpdateError.invalid }
            result.append(byte)
        }
        try Task.checkCancellation()
        return result
    }

    static func check(after installed: CoveVersion, includeBetas: Bool) async throws -> CoveRelease? {
        let data = try await fetch(feed, limit: 4 * 1024 * 1024)
        return try CoveRelease.newest(in: data, after: installed, includeBetas: includeBetas)
    }

    static func download(_ release: CoveRelease, publicKey: Data) async throws -> Data {
        guard let size = release.imageSize, (1...maxImageSize).contains(size) else { throw UpdateError.invalid }
        let signature = try await fetch(release.signature, limit: 64)
        let image = try await fetch(release.image, limit: size)
        try release.verify(image, signature: signature, publicKey: publicKey)
        return image
    }
}
