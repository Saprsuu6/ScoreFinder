import Foundation

public struct SearchEngine: Sendable {
    private let database: IndexDatabase

    public init(database: IndexDatabase) {
        self.database = database
    }

    public func search(
        query: String,
        filter: SearchFilter = SearchFilter(),
        limit: Int = 60
    ) async throws -> [SearchResult] {
        let tokens = TextNormalization.tokenizeQuery(query)
        if tokens.isEmpty {
            let recent = try await database.recentEntries(filter: filter, limit: min(limit, 30))
            return recent.map { row in
                SearchResult(
                    fileID: row.fileID,
                    filePath: row.filePath,
                    fileName: row.fileName,
                    folderPath: row.folderPath,
                    sourceKind: row.sourceKind,
                    documentType: row.documentType,
                    pageNumber: row.pageNumber,
                    totalPages: row.totalPages,
                    displayTitle: bestDisplayTitle(
                        outlineTitle: row.outlineTitle,
                        headerText: row.headerText,
                        fileName: row.fileName,
                        tokens: []
                    ),
                    snippet: row.headerText.components(separatedBy: .newlines).first ?? "",
                    score: 1.0,
                    matchKind: .fileName,
                    ocrUsed: row.ocrUsed
                )
            }
        }

        var resultsByKey: [String: SearchResult] = [:]

        // 1. Primary FTS5 AND prefix search
        let andExpr = tokens.map { TextNormalization.ftsTerm(for: $0) }.joined(separator: " ")
        let primaryRows = try await database.ftsSearch(matchExpression: andExpr, filter: filter, limit: limit)
        for row in primaryRows {
            let item = buildResult(from: row, tokens: tokens, scoreMultiplier: 1.0)
            resultsByKey[item.id] = item
        }

        // 2. Fuzzy fallback on titles/headers/filenames when exact AND yields few matches
        let normalizedQuery = TextNormalization.normalizeForSearch(query)
        if resultsByKey.count < 5 && normalizedQuery.count >= 3 {
            let candidates = try await database.fetchTitleCandidates(filter: filter, limit: 3000)
            for candidate in candidates {
                let key = "\(candidate.fileID):\(candidate.pageNumber)"
                if resultsByKey[key] != nil { continue }

                let titlePool = [
                    candidate.outlineTitle,
                    candidate.headerText.components(separatedBy: .newlines).prefix(4).joined(separator: " "),
                    URL(fileURLWithPath: candidate.fileName).deletingPathExtension().lastPathComponent
                ].filter { !$0.isEmpty }

                var bestFuzzy: (score: Double, line: String)?
                for text in titlePool {
                    if let score = TextNormalization.fuzzyTokenScore(queryTokens: tokens, against: text) {
                        if bestFuzzy == nil || score > bestFuzzy!.score {
                            bestFuzzy = (score, text)
                        }
                    }
                }

                if let bestFuzzy {
                    let displayTitle = bestDisplayTitle(
                        outlineTitle: candidate.outlineTitle,
                        headerText: candidate.headerText,
                        fileName: candidate.fileName,
                        tokens: tokens
                    )
                    let result = SearchResult(
                        fileID: candidate.fileID,
                        filePath: candidate.filePath,
                        fileName: candidate.fileName,
                        folderPath: candidate.folderPath,
                        sourceKind: candidate.sourceKind,
                        documentType: candidate.documentType,
                        pageNumber: candidate.pageNumber,
                        totalPages: candidate.totalPages,
                        displayTitle: displayTitle,
                        snippet: bestFuzzy.line,
                        score: 20.0 + bestFuzzy.score,
                        matchKind: .fuzzy,
                        ocrUsed: candidate.ocrUsed
                    )
                    resultsByKey[key] = result
                }
            }
        }

        // 3. FTS5 OR fallback when multi-word AND + Fuzzy still yield too few hits
        if resultsByKey.count < 5 && tokens.count > 1 {
            let contentTokens = tokens.filter { !TextNormalization.stopWords.contains($0) && $0.count >= 2 }
            let orTokens = contentTokens.isEmpty ? tokens : contentTokens
            let orExpr = orTokens.map { TextNormalization.ftsTerm(for: $0) }.joined(separator: " OR ")
            let secondaryRows = try await database.ftsSearch(matchExpression: orExpr, filter: filter, limit: limit)
            for row in secondaryRows {
                let item = buildResult(from: row, tokens: tokens, scoreMultiplier: 0.3)
                if resultsByKey[item.id] == nil {
                    resultsByKey[item.id] = item
                }
            }
        }

        return resultsByKey.values
            .sorted { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score > rhs.score
                }
                if lhs.fileName != rhs.fileName {
                    return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
                }
                return lhs.pageNumber < rhs.pageNumber
            }
            .prefix(limit)
            .map { $0 }
    }

    private func buildResult(
        from row: RawFTSSearchRow,
        tokens: [String],
        scoreMultiplier: Double
    ) -> SearchResult {
        let matchKind = classifyMatchKind(row: row, tokens: tokens)
        let title = bestDisplayTitle(
            outlineTitle: row.outlineTitle,
            headerText: row.headerText,
            fileName: row.fileName,
            tokens: tokens
        )

        // SQLite FTS5 bm25() returns negative values where more negative = better match.
        let baseRelevance = max(0.1, -row.bm25Rank)
        let kindBonus: Double = switch matchKind {
        case .outline: 100.0
        case .header: 55.0
        case .fileName: 25.0
        case .body: 1.0
        case .fuzzy: 0.5
        }

        // Token overlap: reward documents that match multiple words from query
        let matchedCount = countMatchedTokens(row: row, tokens: tokens)
        let overlapBonus = Double(matchedCount) * 45.0

        let finalScore = (kindBonus + baseRelevance + overlapBonus) * scoreMultiplier

        let cleanSnippet = row.snippet.isEmpty
            ? (row.headerText.components(separatedBy: .newlines).first ?? "")
            : row.snippet

        return SearchResult(
            fileID: row.fileID,
            filePath: row.filePath,
            fileName: row.fileName,
            folderPath: row.folderPath,
            sourceKind: row.sourceKind,
            documentType: row.documentType,
            pageNumber: row.pageNumber,
            totalPages: row.totalPages,
            displayTitle: title,
            snippet: cleanSnippet,
            score: finalScore,
            matchKind: matchKind,
            ocrUsed: row.ocrUsed
        )
    }

    private func classifyMatchKind(row: RawFTSSearchRow, tokens: [String]) -> MatchKind {
        if containsSignificantToken(in: row.outlineTitle, tokens: tokens) {
            return .outline
        }
        if containsSignificantToken(in: row.headerText, tokens: tokens) {
            return .header
        }
        let baseName = URL(fileURLWithPath: row.fileName).deletingPathExtension().lastPathComponent
        if containsSignificantToken(in: baseName, tokens: tokens) {
            return .fileName
        }
        return .body
    }

    private func containsSignificantToken(in text: String, tokens: [String]) -> Bool {
        guard !text.isEmpty, !tokens.isEmpty else { return false }
        let textWords = Set(TextNormalization.tokenizeQuery(text))
        return tokens.contains { token in
            if textWords.contains(token) { return true }
            if token.count >= 3 && !TextNormalization.stopWords.contains(token) {
                return textWords.contains { $0.hasPrefix(token) }
            }
            return false
        }
    }

    private func countMatchedTokens(row: RawFTSSearchRow, tokens: [String]) -> Int {
        guard !tokens.isEmpty else { return 0 }
        let contentTokens = tokens.filter { !TextNormalization.stopWords.contains($0) && $0.count >= 2 }
        let activeTokens = contentTokens.isEmpty ? tokens : contentTokens
        let combined = "\(row.outlineTitle) \(row.headerText) \(row.fileName) \(row.bodyText)"
        let textWords = Set(TextNormalization.tokenizeQuery(combined))
        var count = 0
        for token in activeTokens {
            if textWords.contains(token) {
                count += 1
            } else if token.count >= 3 && !TextNormalization.stopWords.contains(token) {
                if textWords.contains(where: { $0.hasPrefix(token) }) {
                    count += 1
                }
            }
        }
        return count
    }

    private func bestDisplayTitle(
        outlineTitle: String,
        headerText: String,
        fileName: String,
        tokens: [String]
    ) -> String {
        if !outlineTitle.isEmpty {
            return outlineTitle
        }

        let headerLines = headerText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }

        if !tokens.isEmpty,
           let matchingLine = headerLines.first(where: { containsSignificantToken(in: $0, tokens: tokens) }) {
            return matchingLine
        }

        if let firstHeader = headerLines.first {
            return firstHeader
        }

        return URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
    }
}
