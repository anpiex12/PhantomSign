// SPDX-License-Identifier: GPL-2.0-or-later
//
// Foreground HTTPS downloads with progress, cancel and a size limit.
//
// Privacy: an ephemeral session, no cookies, no cache, no credentials, no
// extra headers beyond a generic User-Agent. Requests go only to the URL the
// user entered (and redirects of it, which must also be HTTPS).
//
// Downloads run while PhantomSign is open. A background session is not used:
// it would need extra system integration, and iOS may delay it for hours.

import Foundation
import StorageManager

public enum DownloadError: Error, Equatable, Sendable {
    case network(String)
    case httpStatus(Int)
    case tooLarge(limit: Int64)
    case insecureRedirect
    case cellularNotAllowed
    case notEnoughSpace
    case fileSystem(String)
    case cancelled

    public var message: String {
        switch self {
        case .network(let text): return "Network error: \(text)"
        case .httpStatus(let code):
            return "The server answered with HTTP \(code) (\(HTTPURLResponse.localizedString(forStatusCode: code)))."
        case .tooLarge(let limit):
            return "The file is larger than the limit of \(limit / 1_048_576) MB (Settings › Downloads)."
        case .insecureRedirect: return "The server tried to redirect to an insecure (non-HTTPS) address. The download was stopped."
        case .cellularNotAllowed: return "Downloads over mobile data are turned off in Settings."
        case .notEnoughSpace: return "There is not enough free storage on this iPhone."
        case .fileSystem(let text): return "The file could not be saved: \(text)"
        case .cancelled: return "Cancelled."
        }
    }
}

public struct DownloadedFile: Equatable, Sendable {
    public let id: UUID
    /// Location inside the Staging folder. The caller must move or delete it.
    public let fileURL: URL
    public let suggestedFileName: String
    public let byteCount: Int64
    public let finalURL: URL?
}

public enum DownloadEvent: Sendable {
    case progress(id: UUID, received: Int64, expected: Int64?)
    case finished(id: UUID, result: Result<DownloadedFile, DownloadError>)
}

public final class DownloadEngine: NSObject, @unchecked Sendable {
    public static let userAgent = "PhantomSign"

    private struct Job {
        let id: UUID
        let maxBytes: Int64
        var failure: DownloadError?
        var file: DownloadedFile?
    }

    private let stagingDirectory: URL
    private let onEvent: @Sendable (DownloadEvent) -> Void
    private let lock = NSLock()
    private var jobs: [Int: Job] = [:]           // keyed by task identifier
    private var tasksByID: [UUID: URLSessionDownloadTask] = [:]
    private var session: URLSession!

    public init(
        stagingDirectory: URL,
        configuration: URLSessionConfiguration = DownloadEngine.makeConfiguration(),
        onEvent: @escaping @Sendable (DownloadEvent) -> Void
    ) {
        self.stagingDirectory = stagingDirectory
        self.onEvent = onEvent
        super.init()
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.name = "app.phantomsign.downloads"
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
    }

    public static func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 6 * 60 * 60
        configuration.waitsForConnectivity = false
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        configuration.httpMaximumConnectionsPerHost = 2
        return configuration
    }

    /// Starts a download. `url` must already be validated (HTTPS).
    public func start(id: UUID, url: URL, allowsCellular: Bool, maxBytes: Int64) {
        var request = URLRequest(url: url)
        request.allowsCellularAccess = allowsCellular
        request.httpShouldHandleCookies = false
        let task = session.downloadTask(with: request)
        lock.lock()
        jobs[task.taskIdentifier] = Job(id: id, maxBytes: maxBytes)
        tasksByID[id] = task
        lock.unlock()
        task.resume()
    }

    public func cancel(id: UUID) {
        lock.lock()
        let task = tasksByID[id]
        if let task { jobs[task.taskIdentifier]?.failure = .cancelled }
        lock.unlock()
        task?.cancel()
    }

    public func cancelAll() {
        lock.lock()
        let tasks = Array(tasksByID.values)
        for task in tasks { jobs[task.taskIdentifier]?.failure = .cancelled }
        lock.unlock()
        tasks.forEach { $0.cancel() }
    }

    /// Stops all downloads and releases the session. The engine cannot be used afterwards.
    public func invalidate() {
        session.invalidateAndCancel()
    }

    public var activeCount: Int {
        lock.lock(); defer { lock.unlock() }
        return tasksByID.count
    }

    // MARK: - Helpers

    private func job(for task: URLSessionTask) -> Job? {
        lock.lock(); defer { lock.unlock() }
        return jobs[task.taskIdentifier]
    }

    private func fail(_ task: URLSessionTask, with error: DownloadError) {
        setFailure(task, error)
        task.cancel()
    }

    static func map(_ error: Error) -> DownloadError {
        guard let urlError = error as? URLError else {
            return .network(error.localizedDescription)
        }
        if urlError.code == .cancelled { return .cancelled }
        if urlError.networkUnavailableReason == .cellular { return .cellularNotAllowed }
        return .network(urlError.localizedDescription)
    }

    static let packageExtensions: Set<String> = ["apk", "xapk", "apks", "apkm"]

    static func suggestedName(response: URLResponse?, url: URL?) -> String {
        // Prefer the server's name (Content-Disposition). But iOS appends ".txt" or similar
        // when the server sends no or a generic MIME type, so a package name from the
        // URL wins over a guessed one.
        let fromURL = url.map { SafeFileName.sanitize($0.lastPathComponent, fallback: "") } ?? ""
        let fromServer = response?.suggestedFilename.map { SafeFileName.sanitize($0, fallback: "") } ?? ""
        let raw: String
        if hasPackageExtension(fromServer) {
            raw = fromServer
        } else if hasPackageExtension(fromURL) {
            raw = fromURL
        } else {
            raw = fromServer.isEmpty ? fromURL : fromServer
        }
        var name = SafeFileName.sanitize(raw, fallback: "download.apk")
        if name == "unknown" || !name.contains(".") { name += ".apk" }
        return name
    }

    private static func hasPackageExtension(_ name: String) -> Bool {
        packageExtensions.contains((name as NSString).pathExtension.lowercased())
    }
}

extension DownloadEngine: URLSessionDownloadDelegate {
    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let job = job(for: downloadTask), job.failure == nil else { return }
        let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : nil
        if totalBytesWritten > job.maxBytes || (expected ?? 0) > job.maxBytes {
            fail(downloadTask, with: .tooLarge(limit: job.maxBytes))
            return
        }
        onEvent(.progress(id: job.id, received: totalBytesWritten, expected: expected))
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let job = job(for: downloadTask), job.failure == nil else { return }

        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            setFailure(downloadTask, .httpStatus(http.statusCode))
            return
        }
        // The temporary file is deleted when this method returns, so move it now.
        do {
            let size = Int64((try? location.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            if size > job.maxBytes {
                setFailure(downloadTask, .tooLarge(limit: job.maxBytes))
                return
            }
            try FileManager.default.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
            let target = stagingDirectory.appendingPathComponent("download-\(job.id.uuidString).apk")
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            try FileManager.default.moveItem(at: location, to: target)
            let file = DownloadedFile(
                id: job.id,
                fileURL: target,
                suggestedFileName: Self.suggestedName(response: downloadTask.response, url: downloadTask.currentRequest?.url),
                byteCount: size,
                finalURL: downloadTask.currentRequest?.url
            )
            lock.lock()
            jobs[downloadTask.taskIdentifier]?.file = file
            lock.unlock()
        } catch {
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileWriteOutOfSpaceError {
                setFailure(downloadTask, .notEnoughSpace)
            } else {
                setFailure(downloadTask, .fileSystem(error.localizedDescription))
            }
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let removed = jobs.removeValue(forKey: task.taskIdentifier)
        if let removed { tasksByID.removeValue(forKey: removed.id) }
        lock.unlock()
        guard let job = removed else { return }

        let result: Result<DownloadedFile, DownloadError>
        if let failure = job.failure {
            if let file = job.file { try? FileManager.default.removeItem(at: file.fileURL) }
            result = .failure(failure)
        } else if let error {
            if let file = job.file { try? FileManager.default.removeItem(at: file.fileURL) }
            result = .failure(Self.map(error))
        } else if let file = job.file {
            result = .success(file)
        } else {
            result = .failure(.network("The server ended the connection without sending a file."))
        }
        onEvent(.finished(id: job.id, result: result))
    }

    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard request.url?.scheme?.lowercased() == "https" else {
            fail(task, with: .insecureRedirect)
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    private func setFailure(_ task: URLSessionTask, _ error: DownloadError) {
        lock.lock()
        if jobs[task.taskIdentifier]?.failure == nil {
            jobs[task.taskIdentifier]?.failure = error
        }
        lock.unlock()
    }
}
