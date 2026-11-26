#if os(macOS)
import CoreServices
import Foundation

public final class FolderWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.user.ScoreFinder.fsevents", qos: .utility)
    private let lock = NSLock()
    private var stream: FSEventStreamRef?
    private var pendingPaths = Set<String>()
    private var debounceWorkItem: DispatchWorkItem?
    private let debounceInterval: TimeInterval
    private let onPathsChanged: @Sendable ([String]) -> Void

    public init(
        debounceInterval: TimeInterval = 3.0,
        onPathsChanged: @escaping @Sendable ([String]) -> Void
    ) {
        self.debounceInterval = debounceInterval
        self.onPathsChanged = onPathsChanged
    }

    deinit {
        stop()
    }

    public func updateWatchedPaths(_ paths: [String]) {
        stop()

        let existingPaths = paths.filter {
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: $0, isDirectory: &isDir) && isDir.boolValue
        }
        guard !existingPaths.isEmpty else { return }

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents |
            kFSEventStreamCreateFlagUseCFTypes |
            kFSEventStreamCreateFlagNoDefer
        )

        guard let newStream = FSEventStreamCreate(
            kCFAllocatorDefault,
            { _, clientCallBackInfo, numEvents, eventPaths, _, _ in
                guard let clientCallBackInfo else { return }
                let watcher = Unmanaged<FolderWatcher>.fromOpaque(clientCallBackInfo).takeUnretainedValue()
                let pathsArray = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as? [String] ?? []
                let count = min(numEvents, pathsArray.count)
                if count > 0 {
                    watcher.recordChangedPaths(Array(pathsArray.prefix(count)))
                }
            },
            &context,
            existingPaths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            1.0,
            flags
        ) else {
            return
        }

        FSEventStreamSetDispatchQueue(newStream, queue)
        FSEventStreamStart(newStream)

        lock.lock()
        stream = newStream
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        let activeStream = stream
        stream = nil
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        pendingPaths.removeAll()
        lock.unlock()

        if let activeStream {
            FSEventStreamStop(activeStream)
            FSEventStreamInvalidate(activeStream)
            FSEventStreamRelease(activeStream)
        }
    }

    private func recordChangedPaths(_ paths: [String]) {
        let filtered = paths.filter { path in
            let url = URL(fileURLWithPath: path)
            let name = url.lastPathComponent
            if name == ".DS_Store" || path.contains("/.git/") || path.contains("/.Trash/") {
                return false
            }
            return CloudFileHydrator.supportedDocumentType(for: url) != nil || !name.hasPrefix(".")
        }
        guard !filtered.isEmpty else { return }

        lock.lock()
        pendingPaths.formUnion(filtered)
        debounceWorkItem?.cancel()

        let work = DispatchWorkItem { [weak self] in
            self?.flushPendingPaths()
        }
        debounceWorkItem = work
        lock.unlock()

        queue.asyncAfter(deadline: .now() + debounceInterval, execute: work)
    }

    private func flushPendingPaths() {
        lock.lock()
        let batch = Array(pendingPaths)
        pendingPaths.removeAll()
        debounceWorkItem = nil
        lock.unlock()

        guard !batch.isEmpty else { return }
        onPathsChanged(batch)
    }
}
#else
import Foundation

public final class FolderWatcher: @unchecked Sendable {
    private let onPathsChanged: @Sendable ([String]) -> Void

    public init(
        debounceInterval: TimeInterval = 3.0,
        onPathsChanged: @escaping @Sendable ([String]) -> Void
    ) {
        self.onPathsChanged = onPathsChanged
    }

    public func updateWatchedPaths(_ paths: [String]) {
        // iOS App Sandbox doesn't support FSEvents across system folders.
        // File refreshes occur via document picker or on scene activation.
    }

    public func stop() {}
}
#endif
