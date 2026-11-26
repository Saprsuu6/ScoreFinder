import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
@testable import ScoreFinderCore
import Testing
import UniformTypeIdentifiers

@Suite("ScoreFinderCore")
struct ScoreFinderCoreTests {

    @Test("Поиск по текстовому PDF и приоритет оглавления (PDFOutline)")
    func textPDFAndOutlinePrioritization() async throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pdfURL = dir.appendingPathComponent("JazzStandards.pdf")
        try createTextPDF(
            at: pdfURL,
            pages: [
                ("Foreword", "This anthology mentions autumn in passing inside a long editorial note about standards."),
                ("All The Things You Are", "Key of Ab major. Jerome Kern composition."),
                ("Page Three", "Sheet music notation for Autumn Leaves in G minor."),
                ("Summertime", "George Gershwin classic lullaby.")
            ],
            outlines: [
                (title: "Autumn Leaves", pageIndex: 2) // 0-based index 2 -> page 3
            ]
        )

        let db = try IndexDatabase(inMemory: true)
        let source = SourceFolder(path: dir.path, displayName: "Temp", kind: .custom)
        let indexer = IndexingService(database: db)

        let stream = await indexer.indexSources([source], options: IndexingOptions())
        for await _ in stream {}

        let search = SearchEngine(database: db)
        let results = try await search.search(query: "Autumn Leaves")

        let first = try #require(results.first)
        #expect(first.fileName == "JazzStandards.pdf")
        #expect(first.pageNumber == 3)
        #expect(first.matchKind == .outline)
        #expect(first.displayTitle == "Autumn Leaves")
        #expect(first.ocrUsed == false)
    }

    @Test("Vision OCR находит композицию внутри отсканированного PDF без текстового слоя")
    func scannedPDFUsesVisionOCRAndFindsExactPage() async throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let imgPage1 = try renderTextImage(title: "SONGBOOK COVER", subtitle: "Volume I")
        let imgPage2 = try renderTextImage(title: "BLUE BOSSA", subtitle: "Kenny Dorham")

        let pdfURL = dir.appendingPathComponent("ScannedFakeBook.pdf")
        try createImageOnlyPDF(at: pdfURL, images: [imgPage1, imgPage2])

        let db = try IndexDatabase(inMemory: true)
        let source = SourceFolder(path: dir.path, displayName: "Scans", kind: .iCloudDrive)
        let indexer = IndexingService(database: db)

        let stream = await indexer.indexSources([source], options: IndexingOptions())
        for await _ in stream {}

        let search = SearchEngine(database: db)
        let results = try await search.search(query: "Blue Bossa")

        let hit = try #require(results.first)
        #expect(hit.fileName == "ScannedFakeBook.pdf")
        #expect(hit.pageNumber == 2)
        #expect(hit.ocrUsed == true)
        #expect(hit.sourceKind == .iCloudDrive)
    }

    @Test("Vision OCR находит название композиции в обычном PNG-изображении")
    func imageFileOCRSearch() async throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let img = try renderTextImage(title: "FLY ME TO THE MOON", subtitle: "Bart Howard")
        let pngURL = dir.appendingPathComponent("sheet_photo_01.png")
        try writePNG(img, to: pngURL)

        let db = try IndexDatabase(inMemory: true)
        let source = SourceFolder(path: dir.path, displayName: "Photos", kind: .googleDrive)
        let indexer = IndexingService(database: db)

        let stream = await indexer.indexSources([source], options: IndexingOptions())
        for await _ in stream {}

        let search = SearchEngine(database: db)
        let results = try await search.search(query: "Fly Me To The Moon")

        let hit = try #require(results.first)
        #expect(hit.fileName == "sheet_photo_01.png")
        #expect(hit.documentType == .image)
        #expect(hit.pageNumber == 1)
        #expect(hit.ocrUsed == true)
    }

    @Test("Нечёткий поиск с опечатками и нормализация ё/е")
    func fuzzySearchAndYoNormalization() async throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pdfURL = dir.appendingPathComponent("MixedCollection.pdf")
        try createTextPDF(
            at: pdfURL,
            pages: [
                ("Autumn Leaves", "Standard jazz tune"),
                ("В лесу родилась ёлочка", "Новогодняя песня")
            ],
            outlines: [
                (title: "Autumn Leaves", pageIndex: 0),
                (title: "Ёлочка", pageIndex: 1)
            ]
        )

        let db = try IndexDatabase(inMemory: true)
        let source = SourceFolder(path: dir.path, displayName: "Test", kind: .custom)
        let indexer = IndexingService(database: db)
        for await _ in await indexer.indexSources([source], options: IndexingOptions()) {}

        let search = SearchEngine(database: db)

        // Typo query -> fuzzy fallback
        let typoHits = try await search.search(query: "Autum Leves")
        let typoFirst = try #require(typoHits.first)
        #expect(typoFirst.pageNumber == 1)
        #expect(typoFirst.matchKind == .fuzzy)

        // е instead of ё
        let yoHits = try await search.search(query: "елочка")
        let yoFirst = try #require(yoHits.first)
        #expect(yoFirst.pageNumber == 2)
    }

    @Test("Инкрементальная индексация пропускает неизменённые файлы и удаляет пропавшие")
    func incrementalIndexingAndDeletion() async throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pdfURL = dir.appendingPathComponent("TakeFive.pdf")
        try createTextPDF(
            at: pdfURL,
            pages: [("Take Five", "Paul Desmond 5/4 meter")],
            outlines: []
        )

        let db = try IndexDatabase(inMemory: true)
        let source = SourceFolder(path: dir.path, displayName: "Test", kind: .custom)
        let indexer = IndexingService(database: db)

        var firstProgress = IndexingProgress()
        for await p in await indexer.indexSources([source], options: IndexingOptions()) {
            firstProgress = p
        }
        #expect(firstProgress.totalFiles == 1)
        #expect(firstProgress.skippedUnchanged == 0)

        var secondProgress = IndexingProgress()
        for await p in await indexer.indexSources([source], options: IndexingOptions()) {
            secondProgress = p
        }
        #expect(secondProgress.totalFiles == 0)
        #expect(secondProgress.skippedUnchanged == 1)

        try FileManager.default.removeItem(at: pdfURL)
        for await _ in await indexer.indexSources([source], options: IndexingOptions()) {}

        let search = SearchEngine(database: db)
        let remaining = try await search.search(query: "Take Five")
        #expect(remaining.isEmpty)
    }

    @Test("Экспорт диапазона страниц в отдельный PDF")
    func pageExporterExtractsRange() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sourceURL = dir.appendingPathComponent("Book.pdf")
        try createTextPDF(
            at: sourceURL,
            pages: [
                ("One", "Page 1"),
                ("Two", "Page 2"),
                ("Three", "Page 3"),
                ("Four", "Page 4")
            ],
            outlines: []
        )

        let exportURL = dir.appendingPathComponent("Exported.pdf")
        try PageExporter.exportPages(from: sourceURL, pageRange: 2...3, to: exportURL)

        let exportedDoc = try #require(PDFDocument(url: exportURL))
        #expect(exportedDoc.pageCount == 2)
        let firstExportedText = exportedDoc.page(at: 0)?.string ?? ""
        #expect(firstExportedText.contains("Two"))
    }

    @Test("Обнаружение облачных папок и дедупликация симлинка Google Drive")
    func cloudDiscoveryDeduplicatesSymlinkAndClassifiesPaths() throws {
        let fakeHome = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let fm = FileManager.default
        let iCloudDir = fakeHome.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Музыка", isDirectory: true)
        let googleRealDir = fakeHome.appendingPathComponent("Library/CloudStorage/GoogleDrive-test@gmail.com/My Drive", isDirectory: true)
        try fm.createDirectory(at: iCloudDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: googleRealDir, withIntermediateDirectories: true)

        let googleAccountRoot = fakeHome.appendingPathComponent("Library/CloudStorage/GoogleDrive-test@gmail.com", isDirectory: true)
        let symlinkPath = fakeHome.appendingPathComponent("Google Drive")
        try fm.createSymbolicLink(at: symlinkPath, withDestinationURL: googleAccountRoot)

        let roots = CloudDiscovery.discoverRoots(homeDirectory: fakeHome)
        #expect(roots.count == 2)
        #expect(roots.filter { $0.kind == .iCloudDrive }.count == 1)
        #expect(roots.filter { $0.kind == .googleDrive }.count == 1)

        #expect(CloudDiscovery.classifySourceKind(forPath: iCloudDir.path, homeDirectory: fakeHome) == .iCloudDrive)
        #expect(CloudDiscovery.classifySourceKind(forPath: googleRealDir.path, homeDirectory: fakeHome) == .googleDrive)
        #expect(CloudDiscovery.classifySourceKind(forPath: symlinkPath.path, homeDirectory: fakeHome) == .googleDrive)
        #expect(CloudDiscovery.classifySourceKind(forPath: "/tmp/SomeFolder", homeDirectory: fakeHome) == .custom)
    }

    // MARK: - Helpers

    @Test("Недоступный каталог не стирает существующий индекс")
    func inaccessibleSourceDoesNotWipeIndex() async throws {
        let dir = try makeTempDirectory()
        let pdfURL = dir.appendingPathComponent("Score.pdf")
        try createTextPDF(at: pdfURL, pages: [("Prelude", "J.S. Bach C Major")], outlines: [])

        let db = try IndexDatabase(inMemory: true)
        let sourceID = UUID()
        let source = SourceFolder(id: sourceID, path: dir.path, displayName: "SafeFolder", kind: .custom)
        let indexer = IndexingService(database: db)

        // 1. Initial index
        for await _ in await indexer.indexSources([source], options: IndexingOptions()) {}
        var stats = try await db.stats()
        #expect(stats.fileCount == 1)

        // 2. Folder is deleted / unmounted from disk
        try FileManager.default.removeItem(at: dir)

        // 3. Re-indexing when folder is missing should NOT wipe database
        for await _ in await indexer.indexSources([source], options: IndexingOptions()) {}
        stats = try await db.stats()
        #expect(stats.fileCount == 1) // Database files are preserved!
    }

    @Test("Монотонность расчета прогресса с inFlightBonus")
    func monotonicProgressWithInFlightBonus() {
        var progress = IndexingProgress(totalFiles: 4)
        #expect(progress.fractionCompleted == 0.0)

        // File 1 is on page 10 of 20 (0.5)
        progress.inFlightBonus = 0.5
        #expect(abs(progress.fractionCompleted - 0.125) < 0.001)

        // File 2 also starts and reaches page 2 of 10 (0.2)
        progress.inFlightBonus = 0.5 + 0.2
        #expect(abs(progress.fractionCompleted - 0.175) < 0.001)

        // File 1 finishes: processedFiles becomes 1, its in-flight bonus is removed
        progress.processedFiles = 1
        progress.inFlightBonus = 0.2
        #expect(abs(progress.fractionCompleted - 0.3) < 0.001)
        #expect(progress.fractionCompleted >= 0.175)
    }

    @Test("Отмена индексации прерывает PDFExtractor")
    func cancellationHaltsPDFExtraction() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pdfURL = dir.appendingPathComponent("MultiPage.pdf")
        try createTextPDF(
            at: pdfURL,
            pages: (1...10).map { ("Page \($0)", "Content \($0)") },
            outlines: []
        )

        final class PageCounter: @unchecked Sendable {
            private let lock = NSLock()
            private var _count = 0
            var count: Int {
                lock.lock(); defer { lock.unlock() }
                return _count
            }
            func set(_ val: Int) {
                lock.lock(); defer { lock.unlock() }
                _count = val
            }
        }

        let counter = PageCounter()
        var threwCancellation = false

        do {
            _ = try PDFExtractor.extractPages(
                from: pdfURL,
                options: IndexingOptions(),
                isCancelled: {
                    return counter.count >= 2
                },
                onPageProgress: { page, _ in
                    counter.set(page)
                }
            )
        } catch is CancellationError {
            threwCancellation = true
        }

        #expect(threwCancellation)
        #expect(counter.count <= 3)
    }

    @Test("Отмена задачи корректно останавливает индексацию без ошибок foreign key")
    func taskCancellationHaltsIndexingGracefully() async throws {
        let dir = try makeTempDirectory()
        for i in 1...10 {
            let pdfURL = dir.appendingPathComponent("Score_\(i).pdf")
            try createTextPDF(at: pdfURL, pages: [("Etude \(i)", "Notes \(i)")], outlines: [])
        }

        let db = try IndexDatabase(inMemory: true)
        let sourceID = UUID()
        let source = SourceFolder(id: sourceID, path: dir.path, displayName: "TempSource", kind: .custom)
        try await db.upsertSource(source)
        let indexer = IndexingService(database: db)

        let task = Task {
            let stream = await indexer.indexSources([source], options: IndexingOptions())
            for await _ in stream {}
        }

        try await Task.sleep(nanoseconds: 20_000_000)
        task.cancel()
        try await db.deleteSource(id: sourceID)
        _ = await task.result

        for _ in 0..<100 {
            if await !indexer.currentProgress.isRunning { break }
            try await Task.sleep(nanoseconds: 15_000_000)
        }
        let isRunning = await indexer.currentProgress.isRunning
        #expect(isRunning == false)
    }

    @Test("Устранение поискового шума: предлоги и стоп-слова не вызывают ложных совпадений")
    func stopWordNoisePrevention() async throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let noisePDF = dir.appendingPathComponent("NoiseEtude.pdf")
        try createTextPDF(
            at: noisePDF,
            pages: [
                ("Cover", "Этюды для гитары"),
                ("Page 2", "Изображение 041.tif")
            ],
            outlines: [
                (title: "Изображение 041.tif", pageIndex: 1)
            ]
        )

        let targetPDF = dir.appendingPathComponent("ChildrenAlbum.pdf")
        try createTextPDF(
            at: targetPDF,
            pages: [
                ("Cover", "Школа игры"),
                ("Page 2", "Сладкая греза\nИз Детского альбома\nП. Чайковский")
            ],
            outlines: []
        )

        let db = try IndexDatabase(inMemory: true)
        let source = SourceFolder(path: dir.path, displayName: "Temp", kind: .custom)
        let indexer = IndexingService(database: db)

        let stream = await indexer.indexSources([source], options: IndexingOptions())
        for await _ in stream {}

        let search = SearchEngine(database: db)
        let results = try await search.search(query: "Шарманщик поет.\nИз Детского альбома")

        // 1. Noise file with 'Изображение' must NOT match on 'из'
        let noiseMatch = results.first { $0.fileName == "NoiseEtude.pdf" }
        #expect(noiseMatch == nil)

        // 2. Real match 'Из Детского альбома' must be returned and ranked at top
        let targetMatch = try #require(results.first)
        #expect(targetMatch.fileName == "ChildrenAlbum.pdf")
        #expect(targetMatch.pageNumber == 2)
    }

    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoreFinderTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func createTextPDF(
        at url: URL,
        pages: [(header: String, body: String)],
        outlines: [(title: String, pageIndex: Int)]
    ) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "Test", code: 1)
        }

        for page in pages {
            ctx.beginPDFPage(nil)
            let nsGraphics = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsGraphics

            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 22),
                .foregroundColor: NSColor.black
            ]
            NSString(string: page.header).draw(
                in: CGRect(x: 50, y: 710, width: 512, height: 40),
                withAttributes: headerAttrs
            )

            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13),
                .foregroundColor: NSColor.black
            ]
            NSString(string: page.body).draw(
                in: CGRect(x: 50, y: 200, width: 512, height: 300),
                withAttributes: bodyAttrs
            )

            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
        }

        if !outlines.isEmpty {
            let children: [[String: Any]] = outlines.map { item in
                [
                    kCGPDFOutlineTitle as String: item.title,
                    kCGPDFOutlineDestination as String: item.pageIndex + 1
                ]
            }
            let rootOutline: [String: Any] = [
                kCGPDFOutlineChildren as String: children
            ]
            CGPDFContextSetOutline(ctx, rootOutline as CFDictionary)
        }
        ctx.closePDF()
    }

    private func renderTextImage(title: String, subtitle: String) throws -> CGImage {
        let width = 1200
        let height = 1600
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else {
            throw NSError(domain: "Test", code: 2)
        }

        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let nsGraphics = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsGraphics

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 64),
            .foregroundColor: NSColor.black
        ]
        NSString(string: title).draw(
            in: CGRect(x: 100, y: 1340, width: 1000, height: 120),
            withAttributes: titleAttrs
        )

        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 36),
            .foregroundColor: NSColor.darkGray
        ]
        NSString(string: subtitle).draw(
            in: CGRect(x: 100, y: 1220, width: 1000, height: 80),
            withAttributes: subAttrs
        )

        NSGraphicsContext.restoreGraphicsState()

        guard let image = ctx.makeImage() else {
            throw NSError(domain: "Test", code: 3)
        }
        return image
    }

    private func createImageOnlyPDF(at url: URL, images: [CGImage]) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "Test", code: 4)
        }

        for image in images {
            ctx.beginPDFPage(nil)
            ctx.draw(image, in: mediaBox)
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    private func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "Test", code: 5)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "Test", code: 6)
        }
    }
}
