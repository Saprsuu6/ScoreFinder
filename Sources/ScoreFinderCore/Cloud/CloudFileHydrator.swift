import Foundation

private final class ContinuationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?

    init(_ continuation: CheckedContinuation<Void, any Error>) {
        self.continuation = continuation
    }

    func resume(with result: Result<Void, any Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
    }
}

public enum CloudHydrationError: LocalizedError, Sendable {
    case cloudOnlySkipped(URL)
    case downloadTimedOut(URL)
    case coordinationFailed(URL, String)

    public var errorDescription: String? {
        switch self {
        case .cloudOnlySkipped(let url):
            "Файл «\(url.lastPathComponent)» не скачан локально (пропущен по настройкам)."
        case .downloadTimedOut(let url):
            "Истекло время ожидания загрузки «\(url.lastPathComponent)» из облака."
        case .coordinationFailed(let url, let reason):
            "Не удалось получить доступ к «\(url.lastPathComponent)»: \(reason)"
        }
    }
}

public enum CloudFileHydrator {
    public static let pdfExtensions: Set<String> = ["pdf"]
    public static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp"
    ]

    public static func resolveICloudStub(_ url: URL) -> (isStub: Bool, realURL: URL) {
        let name = url.lastPathComponent
        guard name.hasPrefix("."), name.hasSuffix(".icloud"), name.count > 8 else {
            return (false, url)
        }
        let realName = String(name.dropFirst().dropLast(".icloud".count))
        let realURL = url.deletingLastPathComponent().appendingPathComponent(realName)
        return (true, realURL)
    }

    public static func supportedDocumentType(for url: URL) -> DocumentType? {
        let (_, realURL) = resolveICloudStub(url)
        let ext = realURL.pathExtension.lowercased()
        if pdfExtensions.contains(ext) {
            return .pdf
        }
        if imageExtensions.contains(ext) {
            return .image
        }
        return nil
    }

    public static func isCloudOnlyPlaceholder(_ url: URL) -> Bool {
        let (isStub, realURL) = resolveICloudStub(url)
        if isStub {
            return true
        }
        let keys: Set<URLResourceKey> = [
            .ubiquitousItemDownloadingStatusKey,
            .isUbiquitousItemKey
        ]
        if let values = try? realURL.resourceValues(forKeys: keys),
           values.isUbiquitousItem == true,
           values.ubiquitousItemDownloadingStatus == .notDownloaded {
            return true
        }
        return false
    }

    public static func ensureLocalAvailability(
        for url: URL,
        autoDownload: Bool,
        timeoutSeconds: Double
    ) async throws -> URL {
        let (isStub, realURL) = resolveICloudStub(url)
        let fm = FileManager.default

        if isStub || isUbiquitousNotDownloaded(url: realURL) {
            guard autoDownload else {
                throw CloudHydrationError.cloudOnlySkipped(realURL)
            }

            let targetForDownload = isStub && !fm.fileExists(atPath: realURL.path) ? url : realURL
            try? fm.startDownloadingUbiquitousItem(at: targetForDownload)

            let deadline = ContinuousClock.now + .seconds(max(5, timeoutSeconds))
            while ContinuousClock.now < deadline {
                try Task.checkCancellation()
                if fm.fileExists(atPath: realURL.path),
                   !isUbiquitousNotDownloaded(url: realURL),
                   isReadableHeader(at: realURL) {
                    return realURL
                }
                try await Task.sleep(for: .milliseconds(300))
            }

            if fm.fileExists(atPath: realURL.path), isReadableHeader(at: realURL) {
                return realURL
            }
            throw CloudHydrationError.downloadTimedOut(realURL)
        }

        // File Provider (e.g. Google Drive under ~/Library/CloudStorage on macOS, or Files / FileProvider on iOS)
        let isFileProvider = realURL.path.contains("/Library/CloudStorage/") ||
            isLikelyDatalessFileProviderItem(at: realURL) ||
            !isReadableHeader(at: realURL)

        if isFileProvider {
            if !autoDownload, isLikelyDatalessFileProviderItem(at: realURL) {
                throw CloudHydrationError.cloudOnlySkipped(realURL)
            }
            if !isReadableHeader(at: realURL) || isLikelyDatalessFileProviderItem(at: realURL) {
                guard autoDownload else {
                    throw CloudHydrationError.cloudOnlySkipped(realURL)
                }
                try await coordinateReadHeader(at: realURL, timeoutSeconds: timeoutSeconds)
            }
        }

        return realURL
    }

    private static func isUbiquitousNotDownloaded(url: URL) -> Bool {
        let keys: Set<URLResourceKey> = [
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]
        guard let values = try? url.resourceValues(forKeys: keys),
              values.isUbiquitousItem == true else {
            return false
        }
        return values.ubiquitousItemDownloadingStatus == .notDownloaded
    }

    private static func isLikelyDatalessFileProviderItem(at url: URL) -> Bool {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .fileAllocatedSizeKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let fileSize = values.fileSize, fileSize > 0,
              let allocated = values.fileAllocatedSize else {
            return false
        }
        return allocated == 0
    }

    private static func isReadableHeader(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return false
        }
        defer { try? handle.close() }
        let chunk = try? handle.read(upToCount: 16)
        return (chunk?.isEmpty == false)
    }

    private static func coordinateReadHeader(at url: URL, timeoutSeconds: Double) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let box = ContinuationBox(continuation)

            let queue = DispatchQueue(label: "scorefinder.cloud.coordinate", qos: .utility)
            queue.asyncAfter(deadline: .now() + max(5, timeoutSeconds)) {
                box.resume(with: .failure(CloudHydrationError.downloadTimedOut(url)))
            }

            queue.async {
                var coordError: NSError?
                var innerError: (any Error)?
                let coordinator = NSFileCoordinator(filePresenter: nil)
                coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { readableURL in
                    do {
                        let handle = try FileHandle(forReadingFrom: readableURL)
                        _ = try handle.read(upToCount: 32)
                        try handle.close()
                    } catch {
                        innerError = error
                    }
                }

                if let coordError {
                    box.resume(with: .failure(CloudHydrationError.coordinationFailed(url, coordError.localizedDescription)))
                } else if let innerError {
                    box.resume(with: .failure(CloudHydrationError.coordinationFailed(url, innerError.localizedDescription)))
                } else {
                    box.resume(with: .success(()))
                }
            }
        }
    }
}
