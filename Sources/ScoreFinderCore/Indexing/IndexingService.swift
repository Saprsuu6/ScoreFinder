import Foundation
import OSLog

private let logger = Logger(subsystem: "com.user.ScoreFinder", category: "Indexing")

private final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var _isCancelled = false
    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isCancelled
    }
    func cancel() {
        lock.lock()
        _isCancelled = true
        lock.unlock()
    }
}

private struct DiscoveredWorkItem: Sendable {
    let source: SourceFolder
    let diskURL: URL
    let realURL: URL
    let documentType: DocumentType
    let modifiedAt: TimeInterval
    let fileSize: Int64
}

public actor IndexingService {
    private let database: IndexDatabase
    private let extractionQueue = DispatchQueue(
        label: "com.user.ScoreFinder.extraction",
        qos: .utility,
        attributes: .concurrent
    )
    private var activeProgress = IndexingProgress()
    private var inFlightPages: [String: Double] = [:]

    public var currentProgress: IndexingProgress {
        activeProgress
    }

    public init(database: IndexDatabase) {
        self.database = database
    }

    public func indexSources(
        _ sources: [SourceFolder],
        options: IndexingOptions,
        forceReindex: Bool = false
    ) -> AsyncStream<IndexingProgress> {
        AsyncStream { continuation in
            let task = Task {
                await self.performIndexing(
                    sources: sources,
                    options: options,
                    forceReindex: forceReindex,
                    continuation: continuation
                )
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func indexChangedPaths(
        _ paths: [String],
        in sources: [SourceFolder],
        options: IndexingOptions
    ) async {
        let enabledSources = sources.filter(\.isEnabled)
        guard !enabledSources.isEmpty else { return }

        let fm = FileManager.default
        var handled = Set<String>()

        for rawPath in paths {
            if Task.isCancelled { return }
            let cleanPath = URL(fileURLWithPath: rawPath).standardizedFileURL.path
            guard handled.insert(cleanPath).inserted else { continue }

            guard let matchedSource = enabledSources
                .filter({ cleanPath == $0.path || cleanPath.hasPrefix($0.path + "/") })
                .max(by: { $0.path.count < $1.path.count }) else {
                continue
            }

            let url = URL(fileURLWithPath: cleanPath)
            let (_, realURL) = CloudFileHydrator.resolveICloudStub(url)

            if !fm.fileExists(atPath: url.path) && !fm.fileExists(atPath: realURL.path) {
                try? await database.deleteFile(atPath: realURL.path)
                continue
            }

            guard let docType = CloudFileHydrator.supportedDocumentType(for: url) else {
                continue
            }

            let attrs = fileAttributes(for: url, fallbackURL: realURL)
            let item = DiscoveredWorkItem(
                source: matchedSource,
                diskURL: url,
                realURL: realURL,
                documentType: docType,
                modifiedAt: attrs.modifiedAt,
                fileSize: attrs.fileSize
            )
            _ = await processSingleItem(item, options: options) { _ in }
        }
    }

    private func performIndexing(
        sources: [SourceFolder],
        options: IndexingOptions,
        forceReindex: Bool,
        continuation: AsyncStream<IndexingProgress>.Continuation
    ) async {
        let enabledSources = sources.filter(\.isEnabled)
        activeProgress = IndexingProgress(isRunning: true)
        inFlightPages.removeAll()
        continuation.yield(activeProgress)

        let fm = FileManager.default
        var workItems: [DiscoveredWorkItem] = []
        var skippedUnchanged = 0

        for source in enabledSources {
            if Task.isCancelled { break }
            do {
                try await database.upsertSource(source)

                let rootURL = URL(fileURLWithPath: source.path, isDirectory: true)
                var isDir: ObjCBool = false
                let exists = fm.fileExists(atPath: rootURL.path, isDirectory: &isDir)
                if !exists || !isDir.boolValue {
                    let errItem = IndexingErrorItem(
                        filePath: source.path,
                        fileName: source.displayName,
                        message: "Каталог недоступен или отключён. Индекс файлов сохранён."
                    )
                    activeProgress.errors.append(errItem)
                    continue
                }

                let existing = try await database.existingFileMetadata(forSourceID: source.id)
                let discovered = scanFiles(in: source)

                // Safety guard: if scanFiles returned 0 files, but previously we had files,
                // verify that the directory is readable and not blocked by sandbox/permissions.
                if discovered.isEmpty && !existing.isEmpty {
                    if (try? fm.contentsOfDirectory(atPath: rootURL.path)) == nil {
                        let errItem = IndexingErrorItem(
                            filePath: source.path,
                            fileName: source.displayName,
                            message: "Нет доступа к каталогу. Индекс файлов сохранён."
                        )
                        activeProgress.errors.append(errItem)
                        continue
                    }
                }

                let keepingPaths = Set(discovered.map { $0.realURL.path })
                try await database.deleteMissingFiles(inSourceID: source.id, keepingPaths: keepingPaths)

                for item in discovered {
                    if !forceReindex,
                       let meta = existing[item.realURL.path],
                       meta.lastError == nil,
                       abs(meta.modifiedAt - item.modifiedAt) < 1.0,
                       meta.fileSize == item.fileSize {
                        skippedUnchanged += 1
                    } else {
                        workItems.append(item)
                    }
                }
            } catch {
                let errItem = IndexingErrorItem(
                    filePath: source.path,
                    fileName: source.displayName,
                    message: error.localizedDescription
                )
                activeProgress.errors.append(errItem)
            }
        }

        activeProgress.totalFiles = workItems.count
        activeProgress.skippedUnchanged = skippedUnchanged
        continuation.yield(activeProgress)

        // Process smaller/faster collections first so pieces become searchable immediately,
        // preventing massive 100MB books from blocking the queue.
        workItems.sort { a, b in
            if a.fileSize != b.fileSize {
                return a.fileSize < b.fileSize
            }
            return a.realURL.lastPathComponent < b.realURL.lastPathComponent
        }

        if workItems.isEmpty || Task.isCancelled {
            inFlightPages.removeAll()
            activeProgress.isRunning = false
            activeProgress.inFlightBonus = 0.0
            activeProgress.currentFileName = nil
            activeProgress.currentFolderName = nil
            activeProgress.currentSourceID = nil
            activeProgress.currentPage = nil
            activeProgress.totalPagesInCurrentFile = nil
            activeProgress.isDownloadingFromCloud = false
            continuation.yield(activeProgress)
            continuation.finish()
            return
        }

#if os(iOS)
        let maxConcurrent = max(1, min(2, options.maxConcurrentFiles))
#else
        let maxConcurrent = max(1, min(4, options.maxConcurrentFiles))
#endif
        var nextIndex = 0

        await withTaskGroup(of: IndexingErrorItem?.self) { group in
            func enqueueNext() {
                guard nextIndex < workItems.count, !Task.isCancelled else { return }
                let item = workItems[nextIndex]
                nextIndex += 1

                group.addTask {
                    let err = await self.processSingleItem(item, options: options) { update in
                        Task {
                            await self.emitStatusUpdate(update, continuation: continuation)
                        }
                    }
                    await self.fileDidFinish(fileName: item.realURL.lastPathComponent, continuation: continuation)
                    return err
                }
            }

            for _ in 0..<min(maxConcurrent, workItems.count) {
                enqueueNext()
            }

            for await errorItem in group {
                if let errorItem {
                    activeProgress.errors.append(errorItem)
                }
                activeProgress.isDownloadingFromCloud = false
                continuation.yield(activeProgress)

                if Task.isCancelled {
                    activeProgress.isRunning = false
                    continuation.yield(activeProgress)
                    group.cancelAll()
                    break
                }
                enqueueNext()
            }
        }

        inFlightPages.removeAll()
        activeProgress.isRunning = false
        activeProgress.inFlightBonus = 0.0
        activeProgress.currentFileName = nil
        activeProgress.currentFolderName = nil
        activeProgress.currentSourceID = nil
        activeProgress.currentPage = nil
        activeProgress.totalPagesInCurrentFile = nil
        activeProgress.isDownloadingFromCloud = false
        continuation.yield(activeProgress)
        continuation.finish()
    }

    private enum StatusUpdate: Sendable {
        case downloading(fileName: String, folderName: String, sourceID: UUID)
        case extracting(fileName: String, folderName: String, sourceID: UUID, page: Int, totalPages: Int)
    }

    private func emitStatusUpdate(
        _ update: StatusUpdate,
        continuation: AsyncStream<IndexingProgress>.Continuation
    ) {
        guard activeProgress.isRunning, !Task.isCancelled else { return }
        switch update {
        case .downloading(let fileName, let folderName, let sourceID):
            activeProgress.currentFileName = fileName
            activeProgress.currentFolderName = folderName
            activeProgress.currentSourceID = sourceID
            activeProgress.currentPage = nil
            activeProgress.totalPagesInCurrentFile = nil
            activeProgress.isDownloadingFromCloud = true
        case .extracting(let fileName, let folderName, let sourceID, let page, let totalPages):
            activeProgress.currentFileName = fileName
            activeProgress.currentFolderName = folderName
            activeProgress.currentSourceID = sourceID
            activeProgress.currentPage = page
            activeProgress.totalPagesInCurrentFile = totalPages
            activeProgress.isDownloadingFromCloud = false
            let fraction = min(0.99, max(0.0, Double(page) / Double(max(1, totalPages))))
            inFlightPages[fileName] = fraction
            activeProgress.inFlightBonus = inFlightPages.values.reduce(0.0, +)
        }
        continuation.yield(activeProgress)
    }

    private func fileDidFinish(fileName: String, continuation: AsyncStream<IndexingProgress>.Continuation) {
        inFlightPages.removeValue(forKey: fileName)
        activeProgress.inFlightBonus = inFlightPages.values.reduce(0.0, +)
        activeProgress.processedFiles += 1
        continuation.yield(activeProgress)
    }

    private func processSingleItem(
        _ item: DiscoveredWorkItem,
        options: IndexingOptions,
        onStatus: @escaping @Sendable (StatusUpdate) -> Void
    ) async -> IndexingErrorItem? {
        let fileName = item.realURL.lastPathComponent
        let folderName = item.source.displayName
        let sourceID = item.source.id
        do {
            try Task.checkCancellation()

            onStatus(.extracting(
                fileName: fileName,
                folderName: folderName,
                sourceID: sourceID,
                page: 1,
                totalPages: 1
            ))

            let maxBytes = Int64(max(10, options.maxFileSizeMB)) * 1024 * 1024
            if item.fileSize > maxBytes {
                let msg = "Файл превышает лимит \(options.maxFileSizeMB) МБ."
                try await saveFailure(item: item, message: msg)
                return IndexingErrorItem(filePath: item.realURL.path, fileName: fileName, message: msg)
            }

            if CloudFileHydrator.isCloudOnlyPlaceholder(item.diskURL) ||
                item.realURL.path.contains("/Library/CloudStorage/") {
                onStatus(.downloading(
                    fileName: fileName,
                    folderName: folderName,
                    sourceID: sourceID
                ))
            }

            let localURL = try await CloudFileHydrator.ensureLocalAvailability(
                for: item.diskURL,
                autoDownload: options.autoDownloadCloudFiles,
                timeoutSeconds: options.cloudDownloadTimeoutSeconds
            )

            try Task.checkCancellation()

            let refreshedAttrs = fileAttributes(for: localURL, fallbackURL: item.diskURL)
            if refreshedAttrs.fileSize > maxBytes {
                let msg = "Файл превышает лимит \(options.maxFileSizeMB) МБ."
                try await saveFailure(item: item, message: msg)
                return IndexingErrorItem(filePath: item.realURL.path, fileName: fileName, message: msg)
            }

            let pages: [ExtractedPage]
            switch item.documentType {
            case .pdf:
                let flag = CancellationFlag()
                pages = try await withTaskCancellationHandler {
                    try await runOnExtractionQueue {
                        try PDFExtractor.extractPages(
                            from: localURL,
                            options: options,
                            isCancelled: { flag.isCancelled }
                        ) { page, total in
                            onStatus(.extracting(
                                fileName: fileName,
                                folderName: folderName,
                                sourceID: sourceID,
                                page: page,
                                totalPages: total
                            ))
                        }
                    }
                } onCancel: {
                    flag.cancel()
                }
            case .image:
                onStatus(.extracting(
                    fileName: fileName,
                    folderName: folderName,
                    sourceID: sourceID,
                    page: 1,
                    totalPages: 1
                ))
                let ocrResult = try await runOnExtractionQueue {
                    try VisionOCR.recognizeImage(at: localURL, languages: options.ocrLanguages)
                }
                pages = [
                    ExtractedPage(
                        pageNumber: 1,
                        outlineTitle: "",
                        headerText: ocrResult.headerText,
                        bodyText: ocrResult.bodyText,
                        ocrUsed: true
                    )
                ]
            }

            guard !Task.isCancelled else { return nil }

            try await database.saveIndexedFile(
                sourceID: item.source.id,
                path: item.realURL.path,
                fileName: fileName,
                sourceKind: item.source.kind,
                documentType: item.documentType,
                pageCount: max(1, pages.count),
                modifiedAt: refreshedAttrs.modifiedAt,
                fileSize: refreshedAttrs.fileSize,
                pages: pages,
                lastError: nil
            )
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            guard !Task.isCancelled else { return nil }
            logger.error("Failed to index \(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
            try? await saveFailure(item: item, message: error.localizedDescription)
            return IndexingErrorItem(
                filePath: item.realURL.path,
                fileName: fileName,
                message: error.localizedDescription
            )
        }
    }

    private func saveFailure(item: DiscoveredWorkItem, message: String) async throws {
        try await database.saveIndexedFile(
            sourceID: item.source.id,
            path: item.realURL.path,
            fileName: item.realURL.lastPathComponent,
            sourceKind: item.source.kind,
            documentType: item.documentType,
            pageCount: 0,
            modifiedAt: item.modifiedAt,
            fileSize: item.fileSize,
            pages: [],
            lastError: message
        )
    }

    private func runOnExtractionQueue<T: Sendable>(
        _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            extractionQueue.async {
                do {
                    try Task.checkCancellation()
                    let value = try work()
                    continuation.resume(returning: value)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func scanFiles(in source: SourceFolder) -> [DiscoveredWorkItem] {
        let rootURL = URL(fileURLWithPath: source.path, isDirectory: true)
#if os(iOS)
        let hasAccess = rootURL.startAccessingSecurityScopedResource()
        defer {
            if hasAccess {
                rootURL.stopAccessingSecurityScopedResource()
            }
        }
#endif
        let fm = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isRegularFileKey,
            .contentModificationDateKey,
            .fileSizeKey
        ]

        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsPackageDescendants]
        ) else {
            return []
        }

        let ignoredDirNames: Set<String> = [
            ".git", ".svn", ".Trash", ".Spotlight-V100", ".fseventsd",
            ".TemporaryItems", "node_modules", ".build"
        ]

        var byRealPath: [String: DiscoveredWorkItem] = [:]

        for case let url as URL in enumerator {
            if Task.isCancelled { break }
            let name = url.lastPathComponent
            let values = try? url.resourceValues(forKeys: resourceKeys)

            if values?.isDirectory == true {
                if ignoredDirNames.contains(name) || name.hasPrefix(".") {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard let docType = CloudFileHydrator.supportedDocumentType(for: url) else {
                continue
            }

            let (isStub, realURL) = CloudFileHydrator.resolveICloudStub(url)
            let realPath = realURL.standardizedFileURL.path

            // Prefer concrete local file over .icloud stub if both are seen during sync.
            if isStub && byRealPath[realPath] != nil {
                continue
            }

            let modifiedAt = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
            let fileSize = Int64(values?.fileSize ?? 0)

            byRealPath[realPath] = DiscoveredWorkItem(
                source: source,
                diskURL: url,
                realURL: URL(fileURLWithPath: realPath),
                documentType: docType,
                modifiedAt: modifiedAt,
                fileSize: fileSize
            )
        }

        return Array(byRealPath.values).sorted {
            $0.realURL.lastPathComponent.localizedStandardCompare($1.realURL.lastPathComponent) == .orderedAscending
        }
    }

    private func fileAttributes(for url: URL, fallbackURL: URL) -> (modifiedAt: TimeInterval, fileSize: Int64) {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let values = (try? url.resourceValues(forKeys: keys)) ?? (try? fallbackURL.resourceValues(forKeys: keys))
        let modifiedAt = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
        let fileSize = Int64(values?.fileSize ?? 0)
        return (modifiedAt, fileSize)
    }
}
