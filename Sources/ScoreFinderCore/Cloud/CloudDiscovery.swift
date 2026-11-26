import Foundation

public struct DiscoveredCloudRoot: Identifiable, Hashable, Sendable {
    public let id: String
    public let path: String
    public let displayName: String
    public let kind: SourceKind
    public let suggestedSubfolders: [String]

    public init(
        path: String,
        displayName: String,
        kind: SourceKind,
        suggestedSubfolders: [String] = []
    ) {
        self.id = path
        self.path = path
        self.displayName = displayName
        self.kind = kind
        self.suggestedSubfolders = suggestedSubfolders
    }
}

public enum CloudDiscovery {
#if os(macOS)
    public static func discoverRoots(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [DiscoveredCloudRoot] {
        let fm = FileManager.default
        var roots: [DiscoveredCloudRoot] = []
        var seenCanonicalPaths = Set<String>()

        func appendIfExists(url: URL, displayName: String, kind: SourceKind, preferredSubfolders: [String] = []) {
            let resolved = url.resolvingSymlinksInPath().standardizedFileURL
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: resolved.path, isDirectory: &isDir), isDir.boolValue else {
                return
            }
            let canonical = resolved.path
            guard seenCanonicalPaths.insert(canonical).inserted else {
                return
            }

            let subfolders = discoverSubfolders(in: resolved, preferredNames: preferredSubfolders, fileManager: fm)
            roots.append(
                DiscoveredCloudRoot(
                    path: canonical,
                    displayName: displayName,
                    kind: kind,
                    suggestedSubfolders: subfolders
                )
            )
        }

        // 1. iCloud Drive
        let iCloudURL = homeDirectory
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        appendIfExists(url: iCloudURL, displayName: "iCloud Drive", kind: .iCloudDrive)

        // 2. Google Drive in ~/Library/CloudStorage/GoogleDrive-*
        let cloudStorageURL = homeDirectory.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        if let entries = try? fm.contentsOfDirectory(
            at: cloudStorageURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            let googleEntries = entries
                .filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }

            for entry in googleEntries {
                let rawName = entry.lastPathComponent.replacingOccurrences(of: "GoogleDrive-", with: "")
                let label = rawName.isEmpty ? "Google Drive" : "Google Drive (\(rawName))"
                appendIfExists(
                    url: entry,
                    displayName: label,
                    kind: .googleDrive,
                    preferredSubfolders: ["My Drive", "Мой диск", "Shared drives", "Общие диски"]
                )
            }
        }

        // 3. Fallback symlink ~/Google Drive (deduplicated against CloudStorage)
        let homeGoogleDrive = homeDirectory.appendingPathComponent("Google Drive", isDirectory: true)
        appendIfExists(
            url: homeGoogleDrive,
            displayName: "Google Drive",
            kind: .googleDrive,
            preferredSubfolders: ["My Drive", "Мой диск", "Shared drives", "Общие диски"]
        )

        return roots
    }
#else
    public static func discoverRoots() -> [DiscoveredCloudRoot] {
        var roots: [DiscoveredCloudRoot] = []
        let fm = FileManager.default
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            roots.append(
                DiscoveredCloudRoot(
                    path: docs.path,
                    displayName: "ScoreFinder Documents",
                    kind: .custom,
                    suggestedSubfolders: []
                )
            )
        }
        return roots
    }
#endif

    public static func normalizeUserPath(_ rawPath: String) -> String {
        var trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) ||
            (trimmed.hasPrefix("'") && trimmed.hasSuffix("'")) {
            trimmed = String(trimmed.dropFirst().dropLast())
        }
        let expanded = NSString(string: trimmed).expandingTildeInPath
        return URL(fileURLWithPath: expanded).resolvingSymlinksInPath().standardizedFileURL.path
    }

#if os(macOS)
    public static func classifySourceKind(
        forPath path: String,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> SourceKind {
        let normalized = URL(fileURLWithPath: NSString(string: path).expandingTildeInPath)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path

        let iCloudPrefix = homeDirectory
            .appendingPathComponent("Library/Mobile Documents", isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path

        if normalized == iCloudPrefix || normalized.hasPrefix(iCloudPrefix + "/") || normalized.contains("/com~apple~CloudDocs") {
            return .iCloudDrive
        }

        let cloudStoragePrefix = homeDirectory
            .appendingPathComponent("Library/CloudStorage", isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path

        if (normalized.hasPrefix(cloudStoragePrefix + "/GoogleDrive-") || normalized.contains("/GoogleDrive-")) {
            return .googleDrive
        }

        let homeGoogleDrivePrefix = homeDirectory
            .appendingPathComponent("Google Drive", isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path

        if normalized == homeGoogleDrivePrefix || normalized.hasPrefix(homeGoogleDrivePrefix + "/") {
            return .googleDrive
        }

        return .custom
    }
#else
    public static func classifySourceKind(forPath path: String) -> SourceKind {
        if path.contains("com.apple.CloudDocs") || path.contains("Mobile Documents") {
            return .iCloudDrive
        } else if path.lowercased().contains("googledrive") {
            return .googleDrive
        }
        return .custom
    }
#endif

    private static func discoverSubfolders(
        in root: URL,
        preferredNames: [String],
        fileManager: FileManager
    ) -> [String] {
        guard let children = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var dirs: [URL] = []
        for child in children {
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: child.path, isDirectory: &isDir), isDir.boolValue {
                dirs.append(child)
            }
        }

        dirs.sort { lhs, rhs in
            let lhsPreferred = preferredNames.firstIndex(of: lhs.lastPathComponent) ?? Int.max
            let rhsPreferred = preferredNames.firstIndex(of: rhs.lastPathComponent) ?? Int.max
            if lhsPreferred != rhsPreferred {
                return lhsPreferred < rhsPreferred
            }
            return lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
        }

        return Array(dirs.prefix(12).map(\.path))
    }
}
