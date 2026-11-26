import Foundation

public enum SourceKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case iCloudDrive = "icloud"
    case googleDrive = "google_drive"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .iCloudDrive: "iCloud Drive"
        case .googleDrive: "Google Drive"
        case .custom: "Папка"
        }
    }

    public var systemImage: String {
        switch self {
        case .iCloudDrive: "icloud"
        case .googleDrive: "externaldrive.badge.icloud"
        case .custom: "folder"
        }
    }
}

public struct SourceFolder: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var path: String
    public var displayName: String
    public var kind: SourceKind
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        path: String,
        displayName: String,
        kind: SourceKind,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.path = path
        self.displayName = displayName
        self.kind = kind
        self.isEnabled = isEnabled
    }
}

public enum DocumentType: String, Codable, Sendable, CaseIterable, Identifiable {
    case pdf
    case image

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pdf: "PDF"
        case .image: "Изображения"
        }
    }

    public var systemImage: String {
        switch self {
        case .pdf: "doc.richtext"
        case .image: "photo"
        }
    }
}

public enum MatchKind: String, Codable, Sendable {
    case outline
    case header
    case fileName
    case body
    case fuzzy

    public var badgeTitle: String {
        switch self {
        case .outline: "Оглавление"
        case .header: "Заголовок"
        case .fileName: "Имя файла"
        case .body: "Текст"
        case .fuzzy: "Похожее"
        }
    }
}

public struct ExtractedPage: Sendable, Hashable {
    public let pageNumber: Int
    public let outlineTitle: String
    public let headerText: String
    public let bodyText: String
    public let ocrUsed: Bool

    public init(
        pageNumber: Int,
        outlineTitle: String,
        headerText: String,
        bodyText: String,
        ocrUsed: Bool
    ) {
        self.pageNumber = pageNumber
        self.outlineTitle = outlineTitle
        self.headerText = headerText
        self.bodyText = bodyText
        self.ocrUsed = ocrUsed
    }
}

public struct IndexedFileRecord: Sendable, Hashable {
    public let id: Int64
    public let sourceID: UUID
    public let path: String
    public let fileName: String
    public let sourceKind: SourceKind
    public let documentType: DocumentType
    public let pageCount: Int
    public let modifiedAt: TimeInterval
    public let fileSize: Int64
    public let indexedAt: TimeInterval
    public let lastError: String?

    public init(
        id: Int64,
        sourceID: UUID,
        path: String,
        fileName: String,
        sourceKind: SourceKind,
        documentType: DocumentType,
        pageCount: Int,
        modifiedAt: TimeInterval,
        fileSize: Int64,
        indexedAt: TimeInterval,
        lastError: String?
    ) {
        self.id = id
        self.sourceID = sourceID
        self.path = path
        self.fileName = fileName
        self.sourceKind = sourceKind
        self.documentType = documentType
        self.pageCount = pageCount
        self.modifiedAt = modifiedAt
        self.fileSize = fileSize
        self.indexedAt = indexedAt
        self.lastError = lastError
    }
}

public struct SearchResult: Identifiable, Hashable, Sendable {
    public var id: String { "\(fileID):\(pageNumber)" }
    public let fileID: Int64
    public let filePath: String
    public let fileName: String
    public let folderPath: String
    public let sourceKind: SourceKind
    public let documentType: DocumentType
    public let pageNumber: Int
    public let totalPages: Int
    public let displayTitle: String
    public let snippet: String
    public let score: Double
    public let matchKind: MatchKind
    public let ocrUsed: Bool

    public init(
        fileID: Int64,
        filePath: String,
        fileName: String,
        folderPath: String,
        sourceKind: SourceKind,
        documentType: DocumentType,
        pageNumber: Int,
        totalPages: Int,
        displayTitle: String,
        snippet: String,
        score: Double,
        matchKind: MatchKind,
        ocrUsed: Bool
    ) {
        self.fileID = fileID
        self.filePath = filePath
        self.fileName = fileName
        self.folderPath = folderPath
        self.sourceKind = sourceKind
        self.documentType = documentType
        self.pageNumber = pageNumber
        self.totalPages = totalPages
        self.displayTitle = displayTitle
        self.snippet = snippet
        self.score = score
        self.matchKind = matchKind
        self.ocrUsed = ocrUsed
    }
}

public struct SearchFilter: Equatable, Sendable {
    public var sourceKind: SourceKind?
    public var sourceID: UUID?
    public var documentType: DocumentType?

    public init(
        sourceKind: SourceKind? = nil,
        sourceID: UUID? = nil,
        documentType: DocumentType? = nil
    ) {
        self.sourceKind = sourceKind
        self.sourceID = sourceID
        self.documentType = documentType
    }

    public var isEmpty: Bool {
        sourceKind == nil && sourceID == nil && documentType == nil
    }
}

public struct IndexingErrorItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let filePath: String
    public let fileName: String
    public let message: String
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        filePath: String,
        fileName: String,
        message: String,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.filePath = filePath
        self.fileName = fileName
        self.message = message
        self.timestamp = timestamp
    }
}

public struct IndexingProgress: Sendable {
    public var isRunning: Bool
    public var totalFiles: Int
    public var processedFiles: Int
    public var skippedUnchanged: Int
    public var inFlightBonus: Double
    public var currentFolderName: String?
    public var currentSourceID: UUID?
    public var currentFileName: String?
    public var currentPage: Int?
    public var totalPagesInCurrentFile: Int?
    public var isDownloadingFromCloud: Bool
    public var errors: [IndexingErrorItem]

    public init(
        isRunning: Bool = false,
        totalFiles: Int = 0,
        processedFiles: Int = 0,
        skippedUnchanged: Int = 0,
        inFlightBonus: Double = 0.0,
        currentFolderName: String? = nil,
        currentSourceID: UUID? = nil,
        currentFileName: String? = nil,
        currentPage: Int? = nil,
        totalPagesInCurrentFile: Int? = nil,
        isDownloadingFromCloud: Bool = false,
        errors: [IndexingErrorItem] = []
    ) {
        self.isRunning = isRunning
        self.totalFiles = totalFiles
        self.processedFiles = processedFiles
        self.skippedUnchanged = skippedUnchanged
        self.inFlightBonus = inFlightBonus
        self.currentFolderName = currentFolderName
        self.currentSourceID = currentSourceID
        self.currentFileName = currentFileName
        self.currentPage = currentPage
        self.totalPagesInCurrentFile = totalPagesInCurrentFile
        self.isDownloadingFromCloud = isDownloadingFromCloud
        self.errors = errors
    }

    public var fractionCompleted: Double {
        guard totalFiles > 0 else { return 0 }
        let completed = Double(processedFiles) + inFlightBonus
        return min(1.0, max(0.0, completed / Double(totalFiles)))
    }

    public static let idle = IndexingProgress()
}

public struct IndexStats: Sendable, Equatable {
    public let fileCount: Int
    public let pageCount: Int
    public let ocrPageCount: Int
    public let errorCount: Int

    public init(fileCount: Int = 0, pageCount: Int = 0, ocrPageCount: Int = 0, errorCount: Int = 0) {
        self.fileCount = fileCount
        self.pageCount = pageCount
        self.ocrPageCount = ocrPageCount
        self.errorCount = errorCount
    }
}

public struct IndexingOptions: Sendable, Codable, Equatable {
    public var autoDownloadCloudFiles: Bool
    public var cloudDownloadTimeoutSeconds: Double
    public var maxFileSizeMB: Int
    public var ocrLanguages: [String]
    public var maxConcurrentFiles: Int

    public init(
        autoDownloadCloudFiles: Bool = true,
        cloudDownloadTimeoutSeconds: Double = 60,
        maxFileSizeMB: Int = 250,
        ocrLanguages: [String] = ["en-US", "ru-RU", "it-IT", "fr-FR", "de-DE"],
        maxConcurrentFiles: Int = 3
    ) {
        self.autoDownloadCloudFiles = autoDownloadCloudFiles
        self.cloudDownloadTimeoutSeconds = cloudDownloadTimeoutSeconds
        self.maxFileSizeMB = maxFileSizeMB
        self.ocrLanguages = ocrLanguages
        self.maxConcurrentFiles = maxConcurrentFiles
    }
}
