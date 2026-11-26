import Foundation
import PDFKit

public enum PageExportError: LocalizedError, Sendable {
    case unreadableSource(URL)
    case invalidRange(ClosedRange<Int>, Int)
    case writeFailed(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadableSource(let url):
            "Не удалось открыть исходный PDF «\(url.lastPathComponent)»."
        case .invalidRange(let range, let total):
            "Неверный диапазон страниц \(range.lowerBound)–\(range.upperBound) (всего страниц: \(total))."
        case .writeFailed(let url):
            "Не удалось сохранить экспортированный PDF в «\(url.lastPathComponent)»."
        }
    }
}

public enum PageExporter {
    public static func exportPages(
        from pdfURL: URL,
        pageRange: ClosedRange<Int>,
        to destinationURL: URL
    ) throws {
        guard let sourceDoc = PDFDocument(url: pdfURL) else {
            throw PageExportError.unreadableSource(pdfURL)
        }

        let total = sourceDoc.pageCount
        guard total > 0,
              pageRange.lowerBound >= 1,
              pageRange.upperBound <= total,
              pageRange.lowerBound <= pageRange.upperBound else {
            throw PageExportError.invalidRange(pageRange, total)
        }

        let outputDoc = PDFDocument()
        for oneBasedPage in pageRange {
            if let page = sourceDoc.page(at: oneBasedPage - 1) {
                outputDoc.insert(page, at: outputDoc.pageCount)
            }
        }

        guard outputDoc.write(to: destinationURL) else {
            throw PageExportError.writeFailed(destinationURL)
        }
    }

    public static func createTemporarySinglePagePDF(
        from pdfURL: URL,
        pageNumber: Int
    ) throws -> URL {
        let baseName = pdfURL.deletingPathExtension().lastPathComponent
        let sanitized = baseName.replacingOccurrences(of: "/", with: "-")
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(sanitized) - стр. \(pageNumber).pdf")
        try exportPages(from: pdfURL, pageRange: pageNumber...pageNumber, to: tempURL)
        return tempURL
    }
}
