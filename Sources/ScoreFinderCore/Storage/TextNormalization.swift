import Foundation

public enum TextNormalization {
    public static let stopWords: Set<String> = [
        "в", "и", "к", "с", "у", "о", "из", "по", "на", "от", "до", "за", "под", "над",
        "при", "про", "без", "для", "а", "но", "да", "не", "же", "ли", "бы",
        "the", "in", "on", "at", "to", "for", "of", "and", "a", "an", "is", "by", "with"
    ]

    public static func ftsTerm(for token: String) -> String {
        // Short tokens (<= 2 chars) and stop words must never have prefix wildcard '*'
        if token.count <= 2 || stopWords.contains(token) {
            return "\"\(token)\""
        }
        return "\"\(token)\"*"
    }

    public static func replaceYo(_ text: String) -> String {
        text
            .replacingOccurrences(of: "ё", with: "е")
            .replacingOccurrences(of: "Ё", with: "Е")
    }

    public static func normalizeForSearch(_ text: String) -> String {
        let folded = replaceYo(text)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "ru_RU"))
            .lowercased()
        let scalars = folded.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        return String(scalars)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    public static func tokenizeQuery(_ query: String) -> [String] {
        let normalized = normalizeForSearch(query)
        return normalized
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    public static func damerauLevenshtein(_ a: [Character], _ b: [Character], maxDistance: Int) -> Int? {
        let m = a.count
        let n = b.count
        if abs(m - n) > maxDistance {
            return nil
        }
        if m == 0 { return n <= maxDistance ? n : nil }
        if n == 0 { return m <= maxDistance ? m : nil }

        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        for i in 0...m { dp[i][0] = i }
        for j in 0...n { dp[0][j] = j }

        for i in 1...m {
            var rowMin = Int.max
            for j in 1...n {
                let cost = (a[i - 1] == b[j - 1]) ? 0 : 1
                var val = min(
                    dp[i - 1][j] + 1,
                    min(dp[i][j - 1] + 1, dp[i - 1][j - 1] + cost)
                )
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                    val = min(val, dp[i - 2][j - 2] + 1)
                }
                dp[i][j] = val
                rowMin = min(rowMin, val)
            }
            if rowMin > maxDistance + 1 && i < m - maxDistance {
                return nil
            }
        }

        let result = dp[m][n]
        return result <= maxDistance ? result : nil
    }

    public static func fuzzyTokenScore(queryTokens: [String], against candidateText: String) -> Double? {
        guard !queryTokens.isEmpty else { return nil }
        let candidateTokens = tokenizeQuery(candidateText)
        guard !candidateTokens.isEmpty else { return nil }

        var matchedCount = 0
        var totalPenalty = 0

        for qToken in queryTokens {
            let qChars = Array(qToken)
            let allowedDistance: Int
            switch qChars.count {
            case 0...2: allowedDistance = 0
            case 3...6: allowedDistance = 1
            default: allowedDistance = 2
            }

            var bestDistance: Int?
            for cToken in candidateTokens {
                if cToken.hasPrefix(qToken) || qToken.hasPrefix(cToken) && cToken.count >= 3 {
                    bestDistance = 0
                    break
                }
                if allowedDistance > 0,
                   let d = damerauLevenshtein(qChars, Array(cToken), maxDistance: allowedDistance) {
                    if bestDistance == nil || d < bestDistance! {
                        bestDistance = d
                    }
                    if d == 0 { break }
                }
            }

            if let dist = bestDistance {
                matchedCount += 1
                totalPenalty += dist
            }
        }

        guard matchedCount == queryTokens.count else {
            return nil
        }

        let base = 5.0 * Double(matchedCount) - Double(totalPenalty) * 1.4
        return max(0.5, base)
    }
}
