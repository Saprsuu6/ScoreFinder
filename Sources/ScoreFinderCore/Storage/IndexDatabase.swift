import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum IndexDatabaseError: LocalizedError, Sendable {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): "Не удалось открыть базу индекса: \(msg)"
        case .prepareFailed(let msg): "Ошибка SQL-запроса: \(msg)"
        case .stepFailed(let msg): "Ошибка записи в индекс: \(msg)"
        }
    }
}

public struct ExistingFileMetadata: Sendable {
    public let id: Int64
    public let modifiedAt: TimeInterval
    public let fileSize: Int64
    public let lastError: String?
}

public struct RawFTSSearchRow: Sendable {
    public let fileID: Int64
    public let filePath: String
    public let fileName: String
    public let folderPath: String
    public let sourceKind: SourceKind
    public let documentType: DocumentType
    public let pageNumber: Int
    public let totalPages: Int
    public let outlineTitle: String
    public let headerText: String
    public let bodyText: String
    public let ocrUsed: Bool
    public let bm25Rank: Double
    public let snippet: String
}

public struct TitleCandidateRow: Sendable {
    public let fileID: Int64
    public let filePath: String
    public let fileName: String
    public let folderPath: String
    public let sourceKind: SourceKind
    public let documentType: DocumentType
    public let pageNumber: Int
    public let totalPages: Int
    public let outlineTitle: String
    public let headerText: String
    public let ocrUsed: Bool
}

private final class SQLiteHandle: @unchecked Sendable {
    let pointer: OpaquePointer

    init(path: String) throws {
        var ptr: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(path, &ptr, flags, nil) != SQLITE_OK {
            let msg = ptr.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            if let ptr { sqlite3_close_v2(ptr) }
            throw IndexDatabaseError.openFailed(msg)
        }
        guard let opened = ptr else {
            throw IndexDatabaseError.openFailed("nil handle")
        }
        self.pointer = opened
    }

    deinit {
        sqlite3_close_v2(pointer)
    }
}

public actor IndexDatabase {
    private let handle: SQLiteHandle
    public nonisolated let databasePath: String

    public static func defaultDatabaseURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return appSupport
            .appendingPathComponent("ScoreFinder", isDirectory: true)
            .appendingPathComponent("index.sqlite")
    }

    public init(databaseURL: URL? = nil) throws {
        let targetURL = databaseURL ?? Self.defaultDatabaseURL()
        if targetURL.path != ":memory:" {
            let dir = targetURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        self.databasePath = targetURL.path
        self.handle = try SQLiteHandle(path: targetURL.path)
        try Self.bootstrapSchema(db: handle.pointer)
    }

    public init(inMemory: Bool) throws {
        let path = inMemory ? ":memory:" : Self.defaultDatabaseURL().path
        self.databasePath = path
        self.handle = try SQLiteHandle(path: path)
        try Self.bootstrapSchema(db: handle.pointer)
    }

    private var db: OpaquePointer { handle.pointer }

    private static func bootstrapSchema(db: OpaquePointer) throws {
        let statements = """
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        PRAGMA foreign_keys = ON;
        PRAGMA busy_timeout = 5000;

        CREATE TABLE IF NOT EXISTS sources (
            id TEXT PRIMARY KEY,
            path TEXT NOT NULL UNIQUE,
            display_name TEXT NOT NULL,
            kind TEXT NOT NULL,
            is_enabled INTEGER NOT NULL DEFAULT 1
        );

        CREATE TABLE IF NOT EXISTS files (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            source_id TEXT NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
            path TEXT NOT NULL UNIQUE,
            file_name TEXT NOT NULL,
            source_kind TEXT NOT NULL,
            document_type TEXT NOT NULL,
            page_count INTEGER NOT NULL,
            modified_at REAL NOT NULL,
            file_size INTEGER NOT NULL,
            indexed_at REAL NOT NULL,
            last_error TEXT
        );

        CREATE INDEX IF NOT EXISTS idx_files_source_id ON files(source_id);
        CREATE INDEX IF NOT EXISTS idx_files_path ON files(path);

        CREATE TABLE IF NOT EXISTS pages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            file_id INTEGER NOT NULL REFERENCES files(id) ON DELETE CASCADE,
            page_number INTEGER NOT NULL,
            outline_title TEXT NOT NULL DEFAULT '',
            header_text TEXT NOT NULL DEFAULT '',
            body_text TEXT NOT NULL DEFAULT '',
            ocr_used INTEGER NOT NULL DEFAULT 0,
            UNIQUE(file_id, page_number)
        );

        CREATE INDEX IF NOT EXISTS idx_pages_file_id ON pages(file_id);

        CREATE VIRTUAL TABLE IF NOT EXISTS pages_fts USING fts5(
            page_id UNINDEXED,
            outline_title,
            header_text,
            file_name,
            body_text,
            tokenize='unicode61 remove_diacritics 2'
        );
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, statements, nil, nil, &errMsg) != SQLITE_OK {
            let message = errMsg.map { String(cString: $0) } ?? "schema init error"
            sqlite3_free(errMsg)
            throw IndexDatabaseError.openFailed(message)
        }
    }

    // MARK: - Sources

    public func upsertSource(_ source: SourceFolder) throws {
        let sql = """
        INSERT INTO sources (id, path, display_name, kind, is_enabled)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(path) DO UPDATE SET
            display_name = excluded.display_name,
            kind = excluded.kind,
            is_enabled = excluded.is_enabled;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: source.id.uuidString)
        bindText(stmt, index: 2, value: source.path)
        bindText(stmt, index: 3, value: source.displayName)
        bindText(stmt, index: 4, value: source.kind.rawValue)
        sqlite3_bind_int(stmt, 5, source.isEnabled ? 1 : 0)
        try stepDone(stmt)
    }

    public func setSourceEnabled(id: UUID, isEnabled: Bool) throws {
        let stmt = try prepare("UPDATE sources SET is_enabled = ? WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, isEnabled ? 1 : 0)
        bindText(stmt, index: 2, value: id.uuidString)
        try stepDone(stmt)
    }

    public func deleteSource(id: UUID) throws {
        try inTransaction {
            let deleteFTS = try prepare("""
                DELETE FROM pages_fts
                WHERE page_id IN (
                    SELECT p.id FROM pages p
                    JOIN files f ON f.id = p.file_id
                    WHERE f.source_id = ?
                );
                """)
            defer { sqlite3_finalize(deleteFTS) }
            bindText(deleteFTS, index: 1, value: id.uuidString)
            try stepDone(deleteFTS)

            let deleteSrc = try prepare("DELETE FROM sources WHERE id = ?;")
            defer { sqlite3_finalize(deleteSrc) }
            bindText(deleteSrc, index: 1, value: id.uuidString)
            try stepDone(deleteSrc)
        }
    }

    public func allSources() throws -> [SourceFolder] {
        let stmt = try prepare("SELECT id, path, display_name, kind, is_enabled FROM sources ORDER BY display_name COLLATE NOCASE ASC;")
        defer { sqlite3_finalize(stmt) }
        var result: [SourceFolder] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idStr = columnText(stmt, index: 0),
                  let id = UUID(uuidString: idStr),
                  let path = columnText(stmt, index: 1),
                  let name = columnText(stmt, index: 2),
                  let kindRaw = columnText(stmt, index: 3),
                  let kind = SourceKind(rawValue: kindRaw) else {
                continue
            }
            let enabled = sqlite3_column_int(stmt, 4) != 0
            result.append(SourceFolder(id: id, path: path, displayName: name, kind: kind, isEnabled: enabled))
        }
        return result
    }

    // MARK: - Files & Pages

    public func existingFileMetadata(forSourceID sourceID: UUID) throws -> [String: ExistingFileMetadata] {
        let stmt = try prepare("""
            SELECT id, path, modified_at, file_size, last_error
            FROM files
            WHERE source_id = ?;
            """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: sourceID.uuidString)

        var map: [String: ExistingFileMetadata] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            let id = sqlite3_column_int64(stmt, 0)
            guard let path = columnText(stmt, index: 1) else { continue }
            let modified = sqlite3_column_double(stmt, 2)
            let size = sqlite3_column_int64(stmt, 3)
            let err = columnText(stmt, index: 4)
            map[path] = ExistingFileMetadata(id: id, modifiedAt: modified, fileSize: size, lastError: err)
        }
        return map
    }

    public func saveIndexedFile(
        sourceID: UUID,
        path: String,
        fileName: String,
        sourceKind: SourceKind,
        documentType: DocumentType,
        pageCount: Int,
        modifiedAt: TimeInterval,
        fileSize: Int64,
        pages: [ExtractedPage],
        lastError: String?
    ) throws {
        try inTransaction {
            // Remove previous FTS entries and pages if file existed before.
            let findStmt = try prepare("SELECT id FROM files WHERE path = ?;")
            defer { sqlite3_finalize(findStmt) }
            bindText(findStmt, index: 1, value: path)
            var existingFileID: Int64?
            if sqlite3_step(findStmt) == SQLITE_ROW {
                existingFileID = sqlite3_column_int64(findStmt, 0)
            }

            if let existingFileID {
                let delFTS = try prepare("DELETE FROM pages_fts WHERE page_id IN (SELECT id FROM pages WHERE file_id = ?);")
                defer { sqlite3_finalize(delFTS) }
                sqlite3_bind_int64(delFTS, 1, existingFileID)
                try stepDone(delFTS)

                let delPages = try prepare("DELETE FROM pages WHERE file_id = ?;")
                defer { sqlite3_finalize(delPages) }
                sqlite3_bind_int64(delPages, 1, existingFileID)
                try stepDone(delPages)
            }

            let upsertFile = try prepare("""
                INSERT INTO files (source_id, path, file_name, source_kind, document_type, page_count, modified_at, file_size, indexed_at, last_error)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(path) DO UPDATE SET
                    source_id = excluded.source_id,
                    file_name = excluded.file_name,
                    source_kind = excluded.source_kind,
                    document_type = excluded.document_type,
                    page_count = excluded.page_count,
                    modified_at = excluded.modified_at,
                    file_size = excluded.file_size,
                    indexed_at = excluded.indexed_at,
                    last_error = excluded.last_error;
                """)
            defer { sqlite3_finalize(upsertFile) }
            bindText(upsertFile, index: 1, value: sourceID.uuidString)
            bindText(upsertFile, index: 2, value: path)
            bindText(upsertFile, index: 3, value: fileName)
            bindText(upsertFile, index: 4, value: sourceKind.rawValue)
            bindText(upsertFile, index: 5, value: documentType.rawValue)
            sqlite3_bind_int(upsertFile, 6, Int32(pageCount))
            sqlite3_bind_double(upsertFile, 7, modifiedAt)
            sqlite3_bind_int64(upsertFile, 8, fileSize)
            sqlite3_bind_double(upsertFile, 9, Date().timeIntervalSince1970)
            if let lastError {
                bindText(upsertFile, index: 10, value: lastError)
            } else {
                sqlite3_bind_null(upsertFile, 10)
            }
            try stepDone(upsertFile)

            let fileID: Int64
            if let existingFileID {
                fileID = existingFileID
            } else {
                fileID = sqlite3_last_insert_rowid(db)
            }

            guard !pages.isEmpty else { return }

            let insertPage = try prepare("""
                INSERT INTO pages (file_id, page_number, outline_title, header_text, body_text, ocr_used)
                VALUES (?, ?, ?, ?, ?, ?);
                """)
            defer { sqlite3_finalize(insertPage) }

            let insertFTS = try prepare("""
                INSERT INTO pages_fts (page_id, outline_title, header_text, file_name, body_text)
                VALUES (?, ?, ?, ?, ?);
                """)
            defer { sqlite3_finalize(insertFTS) }

            let cleanFileName = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
            let normalizedFileName = TextNormalization.replaceYo(cleanFileName)

            for page in pages {
                sqlite3_reset(insertPage)
                sqlite3_clear_bindings(insertPage)
                sqlite3_bind_int64(insertPage, 1, fileID)
                sqlite3_bind_int(insertPage, 2, Int32(page.pageNumber))
                bindText(insertPage, index: 3, value: page.outlineTitle)
                bindText(insertPage, index: 4, value: page.headerText)
                bindText(insertPage, index: 5, value: page.bodyText)
                sqlite3_bind_int(insertPage, 6, page.ocrUsed ? 1 : 0)
                try stepDone(insertPage)

                let pageID = sqlite3_last_insert_rowid(db)

                sqlite3_reset(insertFTS)
                sqlite3_clear_bindings(insertFTS)
                sqlite3_bind_int64(insertFTS, 1, pageID)
                bindText(insertFTS, index: 2, value: TextNormalization.replaceYo(page.outlineTitle))
                bindText(insertFTS, index: 3, value: TextNormalization.replaceYo(page.headerText))
                bindText(insertFTS, index: 4, value: normalizedFileName)
                bindText(insertFTS, index: 5, value: TextNormalization.replaceYo(page.bodyText))
                try stepDone(insertFTS)
            }
        }
    }

    public func deleteMissingFiles(inSourceID sourceID: UUID, keepingPaths: Set<String>) throws {
        let existing = try existingFileMetadata(forSourceID: sourceID)
        let toDelete = existing.filter { !keepingPaths.contains($0.key) }
        guard !toDelete.isEmpty else { return }

        try inTransaction {
            let delFTS = try prepare("DELETE FROM pages_fts WHERE page_id IN (SELECT id FROM pages WHERE file_id = ?);")
            defer { sqlite3_finalize(delFTS) }
            let delFile = try prepare("DELETE FROM files WHERE id = ?;")
            defer { sqlite3_finalize(delFile) }

            for (_, meta) in toDelete {
                sqlite3_reset(delFTS)
                sqlite3_bind_int64(delFTS, 1, meta.id)
                try stepDone(delFTS)

                sqlite3_reset(delFile)
                sqlite3_bind_int64(delFile, 1, meta.id)
                try stepDone(delFile)
            }
        }
    }

    public func deleteFile(atPath path: String) throws {
        try inTransaction {
            let find = try prepare("SELECT id FROM files WHERE path = ?;")
            defer { sqlite3_finalize(find) }
            bindText(find, index: 1, value: path)
            guard sqlite3_step(find) == SQLITE_ROW else { return }
            let fileID = sqlite3_column_int64(find, 0)

            let delFTS = try prepare("DELETE FROM pages_fts WHERE page_id IN (SELECT id FROM pages WHERE file_id = ?);")
            defer { sqlite3_finalize(delFTS) }
            sqlite3_bind_int64(delFTS, 1, fileID)
            try stepDone(delFTS)

            let delFile = try prepare("DELETE FROM files WHERE id = ?;")
            defer { sqlite3_finalize(delFile) }
            sqlite3_bind_int64(delFile, 1, fileID)
            try stepDone(delFile)
        }
    }

    public func clearAllIndexedData() throws {
        try inTransaction {
            try exec("DELETE FROM pages_fts;")
            try exec("DELETE FROM pages;")
            try exec("DELETE FROM files;")
        }
    }

    // MARK: - Stats & Errors

    public func stats() throws -> IndexStats {
        let stmt = try prepare("""
            SELECT
                (SELECT COUNT(*) FROM files WHERE last_error IS NULL),
                (SELECT COUNT(*) FROM pages),
                (SELECT COUNT(*) FROM pages WHERE ocr_used = 1),
                (SELECT COUNT(*) FROM files WHERE last_error IS NOT NULL);
            """)
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return IndexStats() }
        return IndexStats(
            fileCount: Int(sqlite3_column_int64(stmt, 0)),
            pageCount: Int(sqlite3_column_int64(stmt, 1)),
            ocrPageCount: Int(sqlite3_column_int64(stmt, 2)),
            errorCount: Int(sqlite3_column_int64(stmt, 3))
        )
    }

    public func indexedErrors() throws -> [IndexingErrorItem] {
        let stmt = try prepare("""
            SELECT path, file_name, last_error, indexed_at
            FROM files
            WHERE last_error IS NOT NULL
            ORDER BY indexed_at DESC;
            """)
        defer { sqlite3_finalize(stmt) }
        var items: [IndexingErrorItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let path = columnText(stmt, index: 0),
                  let name = columnText(stmt, index: 1),
                  let msg = columnText(stmt, index: 2) else {
                continue
            }
            let ts = sqlite3_column_double(stmt, 3)
            items.append(IndexingErrorItem(
                filePath: path,
                fileName: name,
                message: msg,
                timestamp: Date(timeIntervalSince1970: ts)
            ))
        }
        return items
    }

    // MARK: - Search Queries

    public func ftsSearch(
        matchExpression: String,
        filter: SearchFilter,
        limit: Int
    ) throws -> [RawFTSSearchRow] {
        var whereClauses = ["pages_fts MATCH ?", "s.is_enabled = 1"]
        if filter.sourceKind != nil { whereClauses.append("f.source_kind = ?") }
        if filter.sourceID != nil { whereClauses.append("f.source_id = ?") }
        if filter.documentType != nil { whereClauses.append("f.document_type = ?") }

        let sql = """
        SELECT
            f.id,
            f.path,
            f.file_name,
            s.path,
            f.source_kind,
            f.document_type,
            p.page_number,
            f.page_count,
            p.outline_title,
            p.header_text,
            p.body_text,
            p.ocr_used,
            bm25(pages_fts, 0.0, 10.0, 6.0, 3.0, 1.0) AS rank_score,
            snippet(pages_fts, -1, '«', '»', '…', 18) AS snip
        FROM pages_fts
        JOIN pages p ON p.id = pages_fts.page_id
        JOIN files f ON f.id = p.file_id
        JOIN sources s ON s.id = f.source_id
        WHERE \(whereClauses.joined(separator: " AND "))
        ORDER BY rank_score ASC
        LIMIT ?;
        """

        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        var idx: Int32 = 1
        bindText(stmt, index: idx, value: matchExpression); idx += 1
        if let kind = filter.sourceKind {
            bindText(stmt, index: idx, value: kind.rawValue); idx += 1
        }
        if let sourceID = filter.sourceID {
            bindText(stmt, index: idx, value: sourceID.uuidString); idx += 1
        }
        if let docType = filter.documentType {
            bindText(stmt, index: idx, value: docType.rawValue); idx += 1
        }
        sqlite3_bind_int(stmt, idx, Int32(limit))

        var rows: [RawFTSSearchRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let path = columnText(stmt, index: 1),
                  let fileName = columnText(stmt, index: 2),
                  let folderPath = columnText(stmt, index: 3),
                  let kindRaw = columnText(stmt, index: 4),
                  let kind = SourceKind(rawValue: kindRaw),
                  let docRaw = columnText(stmt, index: 5),
                  let docType = DocumentType(rawValue: docRaw) else {
                continue
            }

            rows.append(
                RawFTSSearchRow(
                    fileID: sqlite3_column_int64(stmt, 0),
                    filePath: path,
                    fileName: fileName,
                    folderPath: folderPath,
                    sourceKind: kind,
                    documentType: docType,
                    pageNumber: Int(sqlite3_column_int(stmt, 6)),
                    totalPages: Int(sqlite3_column_int(stmt, 7)),
                    outlineTitle: columnText(stmt, index: 8) ?? "",
                    headerText: columnText(stmt, index: 9) ?? "",
                    bodyText: columnText(stmt, index: 10) ?? "",
                    ocrUsed: sqlite3_column_int(stmt, 11) != 0,
                    bm25Rank: sqlite3_column_double(stmt, 12),
                    snippet: columnText(stmt, index: 13) ?? ""
                )
            )
        }
        return rows
    }

    public func fetchTitleCandidates(
        filter: SearchFilter,
        limit: Int = 2500
    ) throws -> [TitleCandidateRow] {
        var whereClauses = ["s.is_enabled = 1", "f.last_error IS NULL"]
        if filter.sourceKind != nil { whereClauses.append("f.source_kind = ?") }
        if filter.sourceID != nil { whereClauses.append("f.source_id = ?") }
        if filter.documentType != nil { whereClauses.append("f.document_type = ?") }

        let sql = """
        SELECT
            f.id,
            f.path,
            f.file_name,
            s.path,
            f.source_kind,
            f.document_type,
            p.page_number,
            f.page_count,
            p.outline_title,
            p.header_text,
            p.ocr_used
        FROM pages p
        JOIN files f ON f.id = p.file_id
        JOIN sources s ON s.id = f.source_id
        WHERE \(whereClauses.joined(separator: " AND "))
        LIMIT ?;
        """

        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        var idx: Int32 = 1
        if let kind = filter.sourceKind {
            bindText(stmt, index: idx, value: kind.rawValue); idx += 1
        }
        if let sourceID = filter.sourceID {
            bindText(stmt, index: idx, value: sourceID.uuidString); idx += 1
        }
        if let docType = filter.documentType {
            bindText(stmt, index: idx, value: docType.rawValue); idx += 1
        }
        sqlite3_bind_int(stmt, idx, Int32(limit))

        var rows: [TitleCandidateRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let path = columnText(stmt, index: 1),
                  let fileName = columnText(stmt, index: 2),
                  let folderPath = columnText(stmt, index: 3),
                  let kindRaw = columnText(stmt, index: 4),
                  let kind = SourceKind(rawValue: kindRaw),
                  let docRaw = columnText(stmt, index: 5),
                  let docType = DocumentType(rawValue: docRaw) else {
                continue
            }

            rows.append(
                TitleCandidateRow(
                    fileID: sqlite3_column_int64(stmt, 0),
                    filePath: path,
                    fileName: fileName,
                    folderPath: folderPath,
                    sourceKind: kind,
                    documentType: docType,
                    pageNumber: Int(sqlite3_column_int(stmt, 6)),
                    totalPages: Int(sqlite3_column_int(stmt, 7)),
                    outlineTitle: columnText(stmt, index: 8) ?? "",
                    headerText: columnText(stmt, index: 9) ?? "",
                    ocrUsed: sqlite3_column_int(stmt, 10) != 0
                )
            )
        }
        return rows
    }

    public func recentEntries(filter: SearchFilter, limit: Int = 40) throws -> [TitleCandidateRow] {
        var whereClauses = ["s.is_enabled = 1", "f.last_error IS NULL", "p.page_number = 1"]
        if filter.sourceKind != nil { whereClauses.append("f.source_kind = ?") }
        if filter.sourceID != nil { whereClauses.append("f.source_id = ?") }
        if filter.documentType != nil { whereClauses.append("f.document_type = ?") }

        let sql = """
        SELECT
            f.id,
            f.path,
            f.file_name,
            s.path,
            f.source_kind,
            f.document_type,
            p.page_number,
            f.page_count,
            p.outline_title,
            p.header_text,
            p.ocr_used
        FROM pages p
        JOIN files f ON f.id = p.file_id
        JOIN sources s ON s.id = f.source_id
        WHERE \(whereClauses.joined(separator: " AND "))
        ORDER BY f.indexed_at DESC, f.file_name COLLATE NOCASE ASC
        LIMIT ?;
        """

        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        var idx: Int32 = 1
        if let kind = filter.sourceKind {
            bindText(stmt, index: idx, value: kind.rawValue); idx += 1
        }
        if let sourceID = filter.sourceID {
            bindText(stmt, index: idx, value: sourceID.uuidString); idx += 1
        }
        if let docType = filter.documentType {
            bindText(stmt, index: idx, value: docType.rawValue); idx += 1
        }
        sqlite3_bind_int(stmt, idx, Int32(limit))

        var rows: [TitleCandidateRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let path = columnText(stmt, index: 1),
                  let fileName = columnText(stmt, index: 2),
                  let folderPath = columnText(stmt, index: 3),
                  let kindRaw = columnText(stmt, index: 4),
                  let kind = SourceKind(rawValue: kindRaw),
                  let docRaw = columnText(stmt, index: 5),
                  let docType = DocumentType(rawValue: docRaw) else {
                continue
            }

            rows.append(
                TitleCandidateRow(
                    fileID: sqlite3_column_int64(stmt, 0),
                    filePath: path,
                    fileName: fileName,
                    folderPath: folderPath,
                    sourceKind: kind,
                    documentType: docType,
                    pageNumber: Int(sqlite3_column_int(stmt, 6)),
                    totalPages: Int(sqlite3_column_int(stmt, 7)),
                    outlineTitle: columnText(stmt, index: 8) ?? "",
                    headerText: columnText(stmt, index: 9) ?? "",
                    ocrUsed: sqlite3_column_int(stmt, 10) != 0
                )
            )
        }
        return rows
    }

    // MARK: - SQLite Helpers

    private func inTransaction(_ body: () throws -> Void) throws {
        try exec("BEGIN IMMEDIATE;")
        do {
            try body()
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    private func exec(_ sql: String) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let message = errMsg.map { String(cString: $0) } ?? "sqlite error"
            sqlite3_free(errMsg)
            throw IndexDatabaseError.stepFailed(message)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != SQLITE_OK {
            let message = String(cString: sqlite3_errmsg(db))
            throw IndexDatabaseError.prepareFailed(message)
        }
        guard let prepared = stmt else {
            throw IndexDatabaseError.prepareFailed("nil statement")
        }
        return prepared
    }

    private func bindText(_ stmt: OpaquePointer, index: Int32, value: String) {
        _ = value.withCString { cStr in
            sqlite3_bind_text(stmt, index, cStr, -1, sqliteTransient)
        }
    }

    private func columnText(_ stmt: OpaquePointer, index: Int32) -> String? {
        guard let ptr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: ptr)
    }

    private func stepDone(_ stmt: OpaquePointer) throws {
        let code = sqlite3_step(stmt)
        guard code == SQLITE_DONE || code == SQLITE_ROW else {
            let message = String(cString: sqlite3_errmsg(db))
            throw IndexDatabaseError.stepFailed(message)
        }
    }
}
