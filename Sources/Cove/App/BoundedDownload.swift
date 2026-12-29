import Foundation

/// Every request, redirect and final response must match the caller's policy.
/// Limit decoded bytes even for compressed or chunked responses without a size.
enum BoundedDownload {
    enum Failure: Error { case invalid, response(Int?) }
    typealias Policy = @Sendable (URL) -> Bool

    static func session(timeout: TimeInterval, resourceTimeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = resourceTimeout
        return URLSession(configuration: config)
    }

    static func fetch(_ request: URLRequest, using session: URLSession, limit: Int,
                      imageOnly: Bool = false, allowed: @escaping Policy) async throws -> Data {
        guard let url = request.url, allowed(url), limit > 0 else { throw Failure.invalid }
        try Task.checkCancellation()
        let task = session.dataTask(with: request)
        let (stream, sink) = AsyncThrowingStream<Data, Error>.makeStream()
        task.delegate = Transfer(limit: limit, imageOnly: imageOnly, allowed: allowed, sink: sink)
        defer { task.cancel() }
        task.resume()
        var result = Data()
        for try await chunk in stream {
            try Task.checkCancellation()
            result.append(chunk)
        }
        try Task.checkCancellation()
        return result
    }

    // A single task owns this delegate. Its URLSession delivers callbacks
    // in order on the default serial delegate queue.
    private final class Transfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private var remaining: Int
        private let imageOnly: Bool
        private let allowed: Policy
        private let sink: AsyncThrowingStream<Data, Error>.Continuation

        init(limit: Int, imageOnly: Bool, allowed: @escaping Policy,
             sink: AsyncThrowingStream<Data, Error>.Continuation) {
            self.remaining = limit
            self.imageOnly = imageOnly
            self.allowed = allowed
            self.sink = sink
        }

        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(request.url.map(allowed) == true ? request : nil)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
            guard let http = response as? HTTPURLResponse, let url = http.url, allowed(url),
                  http.statusCode == 200, response.expectedContentLength <= Int64(remaining),
                  !imageOnly || http.mimeType?.hasPrefix("image/") == true else {
                sink.finish(throwing: Failure.response((response as? HTTPURLResponse)?.statusCode))
                completionHandler(.cancel)
                return
            }
            completionHandler(.allow)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            guard data.count <= remaining else {
                sink.finish(throwing: Failure.invalid)
                dataTask.cancel()
                return
            }
            remaining -= data.count
            sink.yield(data)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            sink.finish(throwing: error)
        }
    }
}
