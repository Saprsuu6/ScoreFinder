#if os(macOS)
import AppKit
typealias PlatformColor = NSColor
typealias PlatformImage = NSImage
#elseif os(iOS)
import UIKit
typealias PlatformColor = UIColor
typealias PlatformImage = UIImage
#endif
import PDFKit
import ScoreFinderCore
import SwiftUI

struct DocumentPreviewView: View {
    @Bindable var model: AppModel
    @State private var zoomScale: CGFloat = 1.0
    @State private var copiedFeedback = false

    private var l10n: L10n { model.l10n }

    var body: some View {
        if let result = model.selectedResult {
            VStack(spacing: 0) {
                compactHeaderBar(for: result)
                Divider()

                if result.documentType == .pdf {
                    PDFPreviewRepresentable(
                        filePath: result.filePath,
                        pageNumber: model.previewPageNumber,
                        searchQuery: model.query
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ImagePreviewPane(
                        filePath: result.filePath,
                        zoomScale: zoomScale,
                        unreadableMessage: l10n.unreadableImageError
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onChange(of: result.id) {
                zoomScale = 1.0
            }
        } else {
            ContentUnavailableView(
                l10n.previewEmptyTitle,
                systemImage: "music.pages",
                description: Text(l10n.previewEmptyDescription)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func compactHeaderBar(for result: SearchResult) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(result.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(result.fileName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            if result.documentType == .pdf {
                HStack(spacing: 4) {
                    Button {
                        model.goToPage(model.previewPageNumber - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(TactileButtonStyle())
                    .disabled(model.previewPageNumber <= 1)

                    Text(l10n.pageOfTotal(page: model.previewPageNumber, total: max(1, model.previewTotalPages)))
                        .font(.caption.monospacedDigit().weight(.medium))
                        .frame(minWidth: 56)

                    Button {
                        model.goToPage(model.previewPageNumber + 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(TactileButtonStyle())
                    .disabled(model.previewPageNumber >= model.previewTotalPages)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            } else {
                HStack(spacing: 4) {
                    Button {
                        zoomScale = max(0.3, zoomScale - 0.25)
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    .buttonStyle(TactileButtonStyle())

                    Button("100%") {
                        zoomScale = 1.0
                    }
                    .buttonStyle(TactileButtonStyle())
                    .font(.caption)

                    Button {
                        zoomScale = min(4.0, zoomScale + 0.25)
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .buttonStyle(TactileButtonStyle())
                }
            }

            HStack(spacing: 6) {
#if os(macOS)
                if result.documentType == .pdf {
                    Button {
                        model.openExportSheetForCurrentResult()
                    } label: {
                        Image(systemName: "doc.badge.plus")
                    }
                    .buttonStyle(TactileButtonStyle())
                    .help(l10n.exportPDFTooltip)

                    Menu {
                        Button(l10n.openWholeFileInPreview) {
                            model.openInDefaultApp(result)
                        }
                        Button(l10n.openSinglePageInPreview(model.previewPageNumber)) {
                            model.openCurrentPageOnlyInPreview()
                        }
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                    } primaryAction: {
                        model.openInDefaultApp(result)
                    }
                    .help(l10n.openInPreview)
                } else {
                    Button {
                        model.openInDefaultApp(result)
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                    }
                    .buttonStyle(TactileButtonStyle())
                    .help(l10n.openInPreview)
                }

                Button {
                    model.revealInFinder(path: result.filePath)
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(TactileButtonStyle())
                .help(l10n.revealInFinderTooltip)
#endif

                Button {
                    model.copyReference(for: result)
                    copiedFeedback = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copiedFeedback = false
                    }
                } label: {
                    Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copiedFeedback ? Color.accentColor : .primary)
                }
                .buttonStyle(TactileButtonStyle())
                .help(copiedFeedback ? l10n.copiedFeedback : l10n.copyReferenceTooltip)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial)
    }
}

#if os(macOS)
struct PDFPreviewRepresentable: NSViewRepresentable {
    let filePath: String
    let pageNumber: Int
    let searchQuery: String

    final class Coordinator {
        var loadedPath: String?
        var lastPageNumber: Int?
        var lastQuery: String?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = NSColor.underPageBackgroundColor
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        let coordinator = context.coordinator
        var documentChanged = false

        if coordinator.loadedPath != filePath {
            let url = URL(fileURLWithPath: filePath)
            pdfView.document = PDFDocument(url: url)
            coordinator.loadedPath = filePath
            coordinator.lastPageNumber = nil
            coordinator.lastQuery = nil
            documentChanged = true
        }

        guard let document = pdfView.document, document.pageCount > 0 else {
            return
        }

        let targetIndex = max(0, min(document.pageCount - 1, pageNumber - 1))
        let pageChanged = (coordinator.lastPageNumber != pageNumber)
        let queryChanged = (coordinator.lastQuery != searchQuery)

        if documentChanged || pageChanged {
            if let page = document.page(at: targetIndex) {
                pdfView.go(to: page)
            }
            coordinator.lastPageNumber = pageNumber
        }

        if documentChanged || pageChanged || queryChanged {
            coordinator.lastQuery = searchQuery
            highlightMatches(in: pdfView, document: document, pageIndex: targetIndex, query: searchQuery)
        }
    }
}
#elseif os(iOS)
struct PDFPreviewRepresentable: UIViewRepresentable {
    let filePath: String
    let pageNumber: Int
    let searchQuery: String

    final class Coordinator {
        var loadedPath: String?
        var lastPageNumber: Int?
        var lastQuery: String?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = UIColor.secondarySystemBackground
        return pdfView
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        let coordinator = context.coordinator
        var documentChanged = false

        if coordinator.loadedPath != filePath {
            let url = URL(fileURLWithPath: filePath)
            pdfView.document = PDFDocument(url: url)
            coordinator.loadedPath = filePath
            coordinator.lastPageNumber = nil
            coordinator.lastQuery = nil
            documentChanged = true
        }

        guard let document = pdfView.document, document.pageCount > 0 else {
            return
        }

        let targetIndex = max(0, min(document.pageCount - 1, pageNumber - 1))
        let pageChanged = (coordinator.lastPageNumber != pageNumber)
        let queryChanged = (coordinator.lastQuery != searchQuery)

        if documentChanged || pageChanged {
            if let page = document.page(at: targetIndex) {
                pdfView.go(to: page)
            }
            coordinator.lastPageNumber = pageNumber
        }

        if documentChanged || pageChanged || queryChanged {
            coordinator.lastQuery = searchQuery
            highlightMatches(in: pdfView, document: document, pageIndex: targetIndex, query: searchQuery)
        }
    }
}
#endif

private func highlightMatches(
    in pdfView: PDFView,
    document: PDFDocument,
    pageIndex: Int,
    query: String
) {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let targetPage = document.page(at: pageIndex) else {
        pdfView.highlightedSelections = nil
        return
    }

    let options: NSString.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    var selections = document.findString(trimmed, withOptions: options)
        .filter { $0.pages.contains(targetPage) }

    if selections.isEmpty {
        let tokens = TextNormalization.tokenizeQuery(trimmed).filter { $0.count >= 2 }
        for token in tokens {
            let tokenHits = document.findString(token, withOptions: options)
                .filter { $0.pages.contains(targetPage) }
            selections.append(contentsOf: tokenHits)
        }
    }

    for sel in selections {
        sel.color = PlatformColor.systemYellow.withAlphaComponent(0.45)
    }
    pdfView.highlightedSelections = selections.isEmpty ? nil : selections
}

struct ImagePreviewPane: View {
    let filePath: String
    let zoomScale: CGFloat
    let unreadableMessage: String

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
#if os(macOS)
            if let img = NSImage(contentsOfFile: filePath) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(
                        width: max(300, img.size.width * zoomScale * 0.65),
                        height: max(300, img.size.height * zoomScale * 0.65)
                    )
                    .padding(20)
            } else {
                ContentUnavailableView(
                    unreadableMessage,
                    systemImage: "photo.badge.exclamationmark"
                )
            }
#elseif os(iOS)
            if let img = UIImage(contentsOfFile: filePath) {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(
                        width: max(300, img.size.width * zoomScale * 0.65),
                        height: max(300, img.size.height * zoomScale * 0.65)
                    )
                    .padding(20)
            } else {
                ContentUnavailableView(
                    unreadableMessage,
                    systemImage: "photo.badge.exclamationmark"
                )
            }
#endif
        }
#if os(macOS)
        .background(Color(nsColor: .underPageBackgroundColor))
#elseif os(iOS)
        .background(Color(uiColor: .secondarySystemBackground))
#endif
    }
}
