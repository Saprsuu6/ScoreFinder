#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif
import Foundation
import Observation
import ScoreFinderCore

@MainActor
@Observable
final class AppModel {
    private static let optionsDefaultsKey = "ScoreFinder.IndexingOptions.v1"
    private static let autoWatchDefaultsKey = "ScoreFinder.AutoWatch.v1"
    private static let themeDefaultsKey = "ScoreFinder.Theme.v1"
    private static let languageDefaultsKey = "ScoreFinder.Language.v1"

    var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Self.themeDefaultsKey)
            theme.applyToApplication()
        }
    }

    var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageDefaultsKey)
        }
    }

    var l10n: L10n {
        L10n(language: language.resolved())
    }

    var sources: [SourceFolder] = []
    var discoveredCloudRoots: [DiscoveredCloudRoot] = []

    var query: String = ""
    var filter = SearchFilter()
    var results: [SearchResult] = []
    var selectedResultID: String?
    var previewPageNumber: Int = 1
    var previewTotalPages: Int = 1

    var progress = IndexingProgress()
    var stats = IndexStats()
    var storedErrors: [IndexingErrorItem] = []

    var options: IndexingOptions {
        didSet { persistOptions() }
    }

    var autoWatchEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoWatchEnabled, forKey: Self.autoWatchDefaultsKey)
            configureWatcher()
        }
    }

    var searchFocusTrigger: Int = 0
    var showingExportSheet = false
    var showingHelpSheet = false
    var alertMessage: String?

    private var database: IndexDatabase?
    private var searchEngine: SearchEngine?
    private var indexingService: IndexingService?
    private var folderWatcher: FolderWatcher?

    private var didBootstrap = false
    private var indexingTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var watchSyncTask: Task<Void, Never>?
    private var activeSecurityScopedURLs: [String: URL] = [:]
    private var pendingReindex = false
    private var lastReportedProcessedFiles = -1

    var selectedResult: SearchResult? {
        guard let selectedResultID else { return nil }
        return results.first { $0.id == selectedResultID }
    }

    init() {
        if let rawTheme = UserDefaults.standard.string(forKey: Self.themeDefaultsKey),
           let savedTheme = AppTheme(rawValue: rawTheme) {
            self.theme = savedTheme
        } else {
            self.theme = .system
        }

        if let rawLang = UserDefaults.standard.string(forKey: Self.languageDefaultsKey),
           let savedLang = AppLanguage(rawValue: rawLang) {
            self.language = savedLang
        } else {
            self.language = .system
        }

        if let data = UserDefaults.standard.data(forKey: Self.optionsDefaultsKey),
           let decoded = try? JSONDecoder().decode(IndexingOptions.self, from: data) {
            self.options = decoded
        } else {
            self.options = IndexingOptions()
        }

        if UserDefaults.standard.object(forKey: Self.autoWatchDefaultsKey) != nil {
            self.autoWatchEnabled = UserDefaults.standard.bool(forKey: Self.autoWatchDefaultsKey)
        } else {
            self.autoWatchEnabled = true
        }
    }

    func bootstrapIfNeeded() async {
        theme.applyToApplication()
        guard !didBootstrap else { return }
        didBootstrap = true

        discoveredCloudRoots = CloudDiscovery.discoverRoots()

        do {
            let db = try IndexDatabase()
            self.database = db
            self.searchEngine = SearchEngine(database: db)
            self.indexingService = IndexingService(database: db)

            self.sources = try await db.allSources()
#if os(iOS)
            for source in sources {
                let bookmarkKey = "ScoreFinder.Bookmark." + source.path
                var data = UserDefaults.standard.data(forKey: bookmarkKey)
                if data == nil {
                    let legacyKeys = UserDefaults.standard.dictionaryRepresentation().keys.filter {
                        $0.hasPrefix("ScoreFinder.Bookmark.") && $0.hasSuffix(source.path)
                    }
                    if let firstKey = legacyKeys.first {
                        data = UserDefaults.standard.data(forKey: firstKey)
                    }
                }

                if let bookmarkData = data {
                    var isStale = false
                    if let resolvedURL = try? URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale) {
                        if resolvedURL.startAccessingSecurityScopedResource() {
                            activeSecurityScopedURLs[source.path] = resolvedURL
                        }
                        if isStale, let refreshed = try? resolvedURL.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
                            UserDefaults.standard.set(refreshed, forKey: bookmarkKey)
                        }
                    }
                }
            }
#endif
            await refreshStatsAndErrors()
            configureWatcher()
            performSearch()

            if !sources.isEmpty {
                startIndexing(forceReindex: false)
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func refreshCloudRoots() {
        discoveredCloudRoots = CloudDiscovery.discoverRoots()
    }

    func requestSearchFocus() {
        searchFocusTrigger += 1
    }

    func trySearchExample(_ example: String) {
        showingHelpSheet = false
        query = example
        performSearch()
        requestSearchFocus()
    }

    // MARK: - Sources Management

#if os(macOS)
    func pickFolder(startingAt initialDirectoryPath: String? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.prompt = l10n.openPanelPrompt
        panel.message = l10n.openPanelMessage

        if let initialDirectoryPath {
            panel.directoryURL = URL(fileURLWithPath: initialDirectoryPath, isDirectory: true)
        }

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }

        Task {
            for url in panel.urls {
                await addSource(
                    path: url.path,
                    displayName: url.lastPathComponent,
                    kind: CloudDiscovery.classifySourceKind(forPath: url.path),
                    autoIndex: true
                )
            }
        }
    }
#endif

    func addSecurityScopedFolder(url: URL) async {
        let accessGranted = url.startAccessingSecurityScopedResource()
        let normalizedPath = CloudDiscovery.normalizeUserPath(url.path)
        if accessGranted {
            activeSecurityScopedURLs[normalizedPath] = url
        }

        if let bookmark = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(bookmark, forKey: "ScoreFinder.Bookmark." + normalizedPath)
        }

        await addSource(
            path: normalizedPath,
            displayName: url.lastPathComponent.isEmpty ? "Ноты" : url.lastPathComponent,
            kind: CloudDiscovery.classifySourceKind(forPath: normalizedPath),
            autoIndex: true
        )

        if !accessGranted {
            // URL might be local documents without need for security scoped
        }
    }

    func preferredPickerDirectory(for root: DiscoveredCloudRoot) -> String {
        if root.kind == .googleDrive,
           let myDrive = root.suggestedSubfolders.first(where: { path in
               let name = URL(fileURLWithPath: path).lastPathComponent.lowercased()
               return name == "my drive" || name == "мой диск" || name == "мій диск"
           }) {
            return myDrive
        }
        return root.path
    }

    func connectEntireCloudRoot(_ root: DiscoveredCloudRoot) {
        let targetPath = preferredPickerDirectory(for: root)
        let title = l10n.allInSourceKind(root.kind)
        Task {
            await addSource(path: targetPath, displayName: title, kind: root.kind, autoIndex: true)
        }
    }

    func isWholeCloudRoot(_ source: SourceFolder) -> Bool {
        let normalizedSource = CloudDiscovery.normalizeUserPath(source.path)
        for root in discoveredCloudRoots {
            let rootNorm = CloudDiscovery.normalizeUserPath(root.path)
            let preferredNorm = CloudDiscovery.normalizeUserPath(preferredPickerDirectory(for: root))
            if normalizedSource == rootNorm || normalizedSource == preferredNorm {
                return true
            }
        }
        return false
    }

    func cleanDisplayName(for source: SourceFolder) -> String {
        if isWholeCloudRoot(source) {
            return l10n.allInSourceKind(source.kind)
        }
        var name = source.displayName
        for prefix in ["iCloud Drive — ", "Google Drive — "] {
            if name.hasPrefix(prefix) {
                name = String(name.dropFirst(prefix.count))
                break
            }
        }
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: source.path).lastPathComponent
        }
        return name
    }

    func rootTitleParts(_ root: DiscoveredCloudRoot) -> (title: String, subtitle: String?) {
        if root.kind == .googleDrive,
           let openParen = root.displayName.firstIndex(of: "("),
           root.displayName.hasSuffix(")") {
            let title = String(root.displayName[..<openParen]).trimmingCharacters(in: .whitespaces)
            let afterParen = root.displayName.index(after: openParen)
            let beforeClose = root.displayName.index(before: root.displayName.endIndex)
            let subtitle = String(root.displayName[afterParen..<beforeClose]).trimmingCharacters(in: .whitespaces)
            return (title.isEmpty ? "Google Drive" : title, subtitle.isEmpty ? nil : subtitle)
        }
        return (root.displayName, nil)
    }

    func addSource(
        path: String,
        displayName: String,
        kind: SourceKind,
        autoIndex: Bool
    ) async {
        guard let database else { return }
        let normalized = CloudDiscovery.normalizeUserPath(path)

        if let existing = sources.first(where: { $0.path == normalized }) {
            if !existing.isEnabled {
                await toggleSourceEnabled(existing)
            }
            if autoIndex {
                startIndexing(forceReindex: false)
            }
            return
        }

        if let coveringParent = sources.first(where: { $0.isEnabled && normalized.hasPrefix($0.path + "/") }) {
            alertMessage = "Папка «\(displayName)» уже входит в подключённый каталог «\(coveringParent.displayName)»."
            return
        }

        let folder = SourceFolder(
            path: normalized,
            displayName: displayName.isEmpty ? URL(fileURLWithPath: normalized).lastPathComponent : displayName,
            kind: kind,
            isEnabled: true
        )

        do {
            try await database.upsertSource(folder)
            sources = try await database.allSources()
            configureWatcher()
            if autoIndex {
                startIndexing(forceReindex: false)
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func toggleSourceEnabled(_ source: SourceFolder) async {
        guard let database else { return }
        let nextValue = !source.isEnabled
        let wasRunning = progress.isRunning
        if wasRunning {
            cancelIndexing()
        }
        do {
            try await database.setSourceEnabled(id: source.id, isEnabled: nextValue)
            sources = try await database.allSources()
            configureWatcher()
            performSearch()
            if wasRunning {
                if sources.contains(where: \.isEnabled) {
                    startIndexing(forceReindex: false)
                } else {
                    progress = .idle
                }
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func removeSource(_ source: SourceFolder) async {
        guard let database else { return }
        let wasRunning = progress.isRunning
        if wasRunning {
            cancelIndexing()
        }
        do {
            try await database.deleteSource(id: source.id)
            sources = try await database.allSources()
            if filter.sourceID == source.id {
                filter.sourceID = nil
            }
#if os(iOS)
            if let activeURL = activeSecurityScopedURLs.removeValue(forKey: source.path) {
                activeURL.stopAccessingSecurityScopedResource()
            }
            UserDefaults.standard.removeObject(forKey: "ScoreFinder.Bookmark." + source.path)
#endif
            configureWatcher()
            await refreshStatsAndErrors()
            performSearch()
            if wasRunning {
                if sources.contains(where: \.isEnabled) {
                    startIndexing(forceReindex: false)
                } else {
                    progress = .idle
                }
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    // MARK: - Indexing

    func startIndexing(forceReindex: Bool) {
        guard let indexingService else { return }
        if !forceReindex && progress.isRunning {
            pendingReindex = true
            return
        }
        indexingTask?.cancel()
        pendingReindex = false
        lastReportedProcessedFiles = -1

        let currentSources = sources
        let currentOptions = options
        let db = database

        indexingTask = Task {
            if forceReindex, let db {
                try? await db.clearAllIndexedData()
                await refreshStatsAndErrors()
            }

            let stream = await indexingService.indexSources(
                currentSources,
                options: currentOptions,
                forceReindex: forceReindex
            )

            for await update in stream {
                self.progress = update
                let filesCountChanged = (update.processedFiles != self.lastReportedProcessedFiles)
                if (filesCountChanged && update.processedFiles % 5 == 0) || !update.isRunning {
                    self.lastReportedProcessedFiles = update.processedFiles
                    await self.refreshStatsAndErrors()
                    if !self.query.isEmpty {
                        self.performSearch()
                    }
                }
                if !update.isRunning {
                    self.performSearch()
                    if self.pendingReindex {
                        self.pendingReindex = false
                        self.startIndexing(forceReindex: false)
                    }
                }
            }
        }
    }

    func cancelIndexing() {
        indexingTask?.cancel()
        indexingTask = nil
        pendingReindex = false
        progress.isRunning = false
    }

    func rebuildIndexFromScratch() {
        startIndexing(forceReindex: true)
    }

    private func refreshStatsAndErrors() async {
        guard let database else { return }
        do {
            stats = try await database.stats()
            storedErrors = try await database.indexedErrors()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func configureWatcher() {
        folderWatcher?.stop()
        folderWatcher = nil

        guard autoWatchEnabled else { return }
        let enabledPaths = sources.filter(\.isEnabled).map(\.path)
        guard !enabledPaths.isEmpty else { return }

        let watcher = FolderWatcher(debounceInterval: 3.0) { [weak self] changedPaths in
            Task { @MainActor [weak self] in
                self?.handleWatchedPathsChanged(changedPaths)
            }
        }
        watcher.updateWatchedPaths(enabledPaths)
        folderWatcher = watcher
    }

    private func handleWatchedPathsChanged(_ paths: [String]) {
        guard let indexingService, !progress.isRunning else { return }
        let currentSources = sources
        let currentOptions = options

        watchSyncTask?.cancel()
        watchSyncTask = Task {
            await indexingService.indexChangedPaths(paths, in: currentSources, options: currentOptions)
            await refreshStatsAndErrors()
            performSearch()
        }
    }

    // MARK: - Search & Selection

    func performSearch() {
        guard let searchEngine else { return }
        let currentQuery = query
        let currentFilter = filter

        searchTask?.cancel()
        searchTask = Task {
            do {
                let found = try await searchEngine.search(query: currentQuery, filter: currentFilter, limit: 80)
                guard !Task.isCancelled else { return }
                self.results = found
                if let currentID = self.selectedResultID,
                   let stillPresent = found.first(where: { $0.id == currentID }) {
                    self.previewTotalPages = max(1, stillPresent.totalPages)
                } else if let first = found.first {
                    self.selectResult(first)
                } else {
                    self.selectedResultID = nil
                }
            } catch {
                if !Task.isCancelled {
                    self.alertMessage = error.localizedDescription
                }
            }
        }
    }

    func quickSearch(query text: String, filter newFilter: SearchFilter) async -> [SearchResult] {
        guard let searchEngine else { return [] }
        return (try? await searchEngine.search(query: text, filter: newFilter, limit: 25)) ?? []
    }

    func selectResult(_ result: SearchResult) {
        selectedResultID = result.id
        previewPageNumber = max(1, result.pageNumber)
        previewTotalPages = max(1, result.totalPages)
    }

    func selectPreviousResult() {
        guard !results.isEmpty else { return }
        guard let currentID = selectedResultID,
              let idx = results.firstIndex(where: { $0.id == currentID }) else {
            if let first = results.first { selectResult(first) }
            return
        }
        let prevIndex = max(0, idx - 1)
        selectResult(results[prevIndex])
    }

    func selectNextResult() {
        guard !results.isEmpty else { return }
        guard let currentID = selectedResultID,
              let idx = results.firstIndex(where: { $0.id == currentID }) else {
            if let first = results.first { selectResult(first) }
            return
        }
        let nextIndex = min(results.count - 1, idx + 1)
        selectResult(results[nextIndex])
    }

    func goToPage(_ page: Int) {
        let clamped = max(1, min(previewTotalPages, page))
        previewPageNumber = clamped
    }

    // MARK: - File Actions

#if os(macOS)
    func openInDefaultApp(_ result: SearchResult) {
        let url = URL(fileURLWithPath: result.filePath)
        NSWorkspace.shared.open(url)
    }

    func openCurrentPageOnlyInPreview() {
        guard let result = selectedResult, result.documentType == .pdf else { return }
        do {
            let tempURL = try PageExporter.createTemporarySinglePagePDF(
                from: URL(fileURLWithPath: result.filePath),
                pageNumber: previewPageNumber
            )
            NSWorkspace.shared.open(tempURL)
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func revealInFinder(path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func exportPages(from result: SearchResult, range: ClosedRange<Int>) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        let baseName = URL(fileURLWithPath: result.fileName).deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = l10n.exportFileDefaultName(baseName: baseName, range: range)

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            try PageExporter.exportPages(
                from: URL(fileURLWithPath: result.filePath),
                pageRange: range,
                to: destURL
            )
            NSWorkspace.shared.activateFileViewerSelecting([destURL])
        } catch {
            alertMessage = error.localizedDescription
        }
    }
#endif

    func createExportedPDF(from result: SearchResult, range: ClosedRange<Int>) throws -> URL {
        let baseName = URL(fileURLWithPath: result.fileName).deletingPathExtension().lastPathComponent
        let exportName = l10n.exportFileDefaultName(baseName: baseName, range: range)
        let exportsDir = FileManager.default.temporaryDirectory.appendingPathComponent("ScoreFinderExports", isDirectory: true)
        if FileManager.default.fileExists(atPath: exportsDir.path) {
            try? FileManager.default.removeItem(at: exportsDir)
        }
        try FileManager.default.createDirectory(at: exportsDir, withIntermediateDirectories: true)
        let destURL = exportsDir.appendingPathComponent(exportName)
        try PageExporter.exportPages(
            from: URL(fileURLWithPath: result.filePath),
            pageRange: range,
            to: destURL
        )
        return destURL
    }

    func copyReference(for result: SearchResult) {
        let reference = l10n.copiedReferenceString(
            fileName: result.fileName,
            page: previewPageNumber,
            isPDF: result.documentType == .pdf
        )
#if os(macOS)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(reference, forType: .string)
#elseif os(iOS)
        UIPasteboard.general.string = reference
#endif
    }

    func openExportSheetForCurrentResult() {
        guard selectedResult?.documentType == .pdf else { return }
        showingExportSheet = true
    }

    // MARK: - Persistence

    private func persistOptions() {
        if let data = try? JSONEncoder().encode(options) {
            UserDefaults.standard.set(data, forKey: Self.optionsDefaultsKey)
        }
    }
}
