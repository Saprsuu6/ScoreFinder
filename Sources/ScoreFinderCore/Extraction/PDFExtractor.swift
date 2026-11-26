import CoreGraphics
import Foundation
import PDFKit

public enum PDFExtractionError: LocalizedError, Sendable {
    case unreadablePDF(URL)
    case encryptedPDF(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadablePDF(let url):
            "Не удалось открыть PDF «\(url.lastPathComponent)»."
        case .encryptedPDF(let url):
            "PDF «\(url.lastPathComponent)» защищён паролем."
        }
    }
}

public enum PDFExtractor {
    private static let minimumMeaningfulCharsForTextLayer = 20

    public static func extractOutlineMap(from document: PDFDocument) -> [Int: [String]] {
        guard let root = document.outlineRoot else {
            return [:]
        }

        var map: [Int: [String]] = [:]
        var visited = Set<ObjectIdentifier>()

        func traverse(_ node: PDFOutline, depth: Int) {
            guard depth < 16 else { return }
            let id = ObjectIdentifier(node)
            guard visited.insert(id).inserted else { return }

            if let rawLabel = node.label?.trimmingCharacters(in: .whitespacesAndNewlines),
               !rawLabel.isEmpty {
                let destinationPage = node.destination?.page
                    ?? (node.action as? PDFActionGoTo)?.destination.page
                if let destinationPage {
                    let pageIndex = document.index(for: destinationPage)
                    if pageIndex != NSNotFound, pageIndex >= 0 {
                        let pageNumber = pageIndex + 1
                        var existing = map[pageNumber, default: []]
                        if !existing.contains(rawLabel) {
                            existing.append(rawLabel)
                            map[pageNumber] = existing
                        }
                    }
                }
            }

            for childIndex in 0..<node.numberOfChildren {
                if let child = node.child(at: childIndex) {
                    traverse(child, depth: depth + 1)
                }
            }
        }

        traverse(root, depth: 0)
        return map
    }

    public static func extractPages(
        from url: URL,
        options: IndexingOptions,
        isCancelled: (@Sendable () -> Bool)? = nil,
        onPageProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) throws -> [ExtractedPage] {
        guard let document = PDFDocument(url: url) else {
            throw PDFExtractionError.unreadablePDF(url)
        }

        if document.isLocked && !document.unlock(withPassword: "") {
            throw PDFExtractionError.encryptedPDF(url)
        }

        let pageCount = document.pageCount
        guard pageCount > 0 else {
            return []
        }

        let outlineMap = extractOutlineMap(from: document)
        var extractedPages: [ExtractedPage] = []
        extractedPages.reserveCapacity(pageCount)

        for index in 0..<pageCount {
            if isCancelled?() == true || Task.isCancelled {
                throw CancellationError()
            }
            let pageNumber = index + 1
            onPageProgress?(pageNumber, pageCount)

            let pageResult: ExtractedPage = try autoreleasepool {
                guard let page = document.page(at: index) else {
                    return ExtractedPage(
                        pageNumber: pageNumber,
                        outlineTitle: outlineMap[pageNumber, default: []].joined(separator: " • "),
                        headerText: "",
                        bodyText: "",
                        ocrUsed: false
                    )
                }

                let outlineTitle = outlineMap[pageNumber, default: []].joined(separator: " • ")
                let rawText = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

                // Fast path 1: Document Outline (Bookmarks/TOC) already has the exact piece/chapter name
                if !outlineTitle.isEmpty {
                    return ExtractedPage(
                        pageNumber: pageNumber,
                        outlineTitle: outlineTitle,
                        headerText: outlineTitle,
                        bodyText: rawText.isEmpty ? outlineTitle : "\(outlineTitle)\n\(rawText)",
                        ocrUsed: false
                    )
                }

                // Fast path 2: Digital text layer with meaningful characters
                if countMeaningfulCharacters(in: rawText) >= minimumMeaningfulCharsForTextLayer {
                    let header = extractHeaderFromTextLayer(page: page, fallbackText: rawText)
                    return ExtractedPage(
                        pageNumber: pageNumber,
                        outlineTitle: outlineTitle,
                        headerText: header,
                        bodyText: rawText,
                        ocrUsed: false
                    )
                }

                // Scanned sheet music:
                // Pages 1-3 usually contain the Title and Table of Contents (Содержание).
                // Later pages contain music staves: we only scan the top Header Zone (title & composer)
                // using fast OCR to avoid wasting time on musical noteheads and staves.
                let isLikelyTOCPage = pageNumber <= 3
                let headerZoneOnly = !isLikelyTOCPage
                let headerHeightFraction: CGFloat = headerZoneOnly ? 0.35 : 1.0
                let useFastOCR = !isLikelyTOCPage

                if let cgImage = renderPageToCGImage(page: page, heightFraction: headerHeightFraction) {
                    let ocr = try VisionOCR.recognize(
                        cgImage: cgImage,
                        languages: options.ocrLanguages,
                        fastMode: useFastOCR
                    )
                    let combinedBody: String
                    if rawText.isEmpty {
                        combinedBody = ocr.bodyText
                    } else if ocr.bodyText.isEmpty {
                        combinedBody = rawText
                    } else {
                        combinedBody = "\(rawText)\n\(ocr.bodyText)"
                    }
                    let header = ocr.headerText.isEmpty
                        ? firstLines(of: combinedBody, count: 3)
                        : ocr.headerText

                    return ExtractedPage(
                        pageNumber: pageNumber,
                        outlineTitle: outlineTitle,
                        headerText: header,
                        bodyText: combinedBody,
                        ocrUsed: true
                    )
                }

                return ExtractedPage(
                    pageNumber: pageNumber,
                    outlineTitle: outlineTitle,
                    headerText: firstLines(of: rawText, count: 3),
                    bodyText: rawText,
                    ocrUsed: false
                )
            }

            extractedPages.append(pageResult)
        }

        return extractedPages
    }

    private static func extractHeaderFromTextLayer(page: PDFPage, fallbackText: String) -> String {
        let bounds = page.bounds(for: .cropBox)
        if bounds.width > 10, bounds.height > 10 {
            let headerHeight = bounds.height * 0.28
            let topRect = CGRect(
                x: bounds.minX,
                y: bounds.maxY - headerHeight,
                width: bounds.width,
                height: headerHeight
            )
            if let selectionText = page.selection(for: topRect)?.string?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               countMeaningfulCharacters(in: selectionText) >= 2 {
                return selectionText
            }
        }
        return firstLines(of: fallbackText, count: 3)
    }

    private static func renderPageToCGImage(page: PDFPage, heightFraction: CGFloat = 1.0) -> CGImage? {
        let fullBounds = page.bounds(for: .cropBox)
        guard fullBounds.width > 1, fullBounds.height > 1 else {
            return nil
        }

        let clampedFraction = max(0.1, min(1.0, heightFraction))
        let targetHeight = fullBounds.height * clampedFraction
        let targetBounds = CGRect(
            x: fullBounds.minX,
            y: fullBounds.maxY - targetHeight,
            width: fullBounds.width,
            height: targetHeight
        )

        // Target ~160 DPI (72pt * 2.0), capped to 2000px to keep OCR fast and memory bounded
        let maxDimension: CGFloat = 2000
        let longestSide = max(targetBounds.width, targetBounds.height)
        let scale = min(2.0, maxDimension / longestSide)

        let pixelWidth = max(1, Int((targetBounds.width * scale).rounded(.up)))
        let pixelHeight = max(1, Int((targetBounds.height * scale).rounded(.up)))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue

        guard let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

        context.saveGState()
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -targetBounds.minX, y: -targetBounds.minY)
        page.draw(with: .cropBox, to: context)
        context.restoreGState()

        return context.makeImage()
    }

    private static func countMeaningfulCharacters(in text: String) -> Int {
        var count = 0
        for scalar in text.unicodeScalars where CharacterSet.alphanumerics.contains(scalar) {
            count += 1
        }
        return count
    }

    private static func firstLines(of text: String, count: Int) -> String {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(count)
            .joined(separator: "\n")
    }
}
