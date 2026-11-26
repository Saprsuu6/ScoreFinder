import CoreGraphics
import Foundation
import ImageIO
import Vision

public struct OCRPageResult: Sendable, Hashable {
    public let headerText: String
    public let bodyText: String

    public init(headerText: String, bodyText: String) {
        self.headerText = headerText
        self.bodyText = bodyText
    }
}

public enum VisionOCRError: LocalizedError, Sendable {
    case unreadableImage(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadableImage(let url):
            "Не удалось декодировать изображение «\(url.lastPathComponent)»."
        }
    }
}

public enum VisionOCR {
    public static func recognize(
        cgImage: CGImage,
        languages: [String],
        regionOfInterest: CGRect? = nil,
        fastMode: Bool = false
    ) throws -> OCRPageResult {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fastMode ? .fast : .accurate
        request.usesLanguageCorrection = !fastMode
        request.automaticallyDetectsLanguage = !fastMode
        if let regionOfInterest {
            request.regionOfInterest = regionOfInterest
        }
        if !languages.isEmpty {
            request.recognitionLanguages = languages
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])

        let observations = request.results ?? []
        guard !observations.isEmpty else {
            return OCRPageResult(headerText: "", bodyText: "")
        }

        // Vision coordinates have origin at bottom-left (0...1).
        // Sort top-to-bottom, and left-to-right within the same visual line.
        let sorted = observations.sorted { lhs, rhs in
            let yDiff = abs(lhs.boundingBox.midY - rhs.boundingBox.midY)
            if yDiff > 0.015 {
                return lhs.boundingBox.midY > rhs.boundingBox.midY
            }
            return lhs.boundingBox.minX < rhs.boundingBox.minX
        }

        var headerLines: [String] = []
        var bodyLines: [String] = []

        for observation in sorted {
            guard let text = observation.topCandidates(1).first?.string
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else {
                continue
            }

            bodyLines.append(text)

            let box = observation.boundingBox
            let isTopZone = box.midY >= 0.72
            let isLargeUpperTitle = box.height >= 0.028 && box.midY >= 0.45
            if (isTopZone || isLargeUpperTitle), isMeaningfulHeaderCandidate(text) {
                headerLines.append(text)
            }
        }

        if headerLines.isEmpty {
            headerLines = Array(bodyLines.filter(isMeaningfulHeaderCandidate).prefix(3))
        }

        return OCRPageResult(
            headerText: headerLines.joined(separator: "\n"),
            bodyText: bodyLines.joined(separator: "\n")
        )
    }

    public static func recognizeImage(
        at url: URL,
        languages: [String]
    ) throws -> OCRPageResult {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            throw VisionOCRError.unreadableImage(url)
        }

        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 2600
        ]

        let cgImage: CGImage? =
            CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)

        guard let cgImage else {
            throw VisionOCRError.unreadableImage(url)
        }

        return try recognize(cgImage: cgImage, languages: languages)
    }

    private static func isMeaningfulHeaderCandidate(_ text: String) -> Bool {
        let alnumCount = text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.count
        return alnumCount >= 2
    }
}
