#if os(macOS)
import AppKit
import ScoreFinderCore
import SwiftUI

struct MenuBarSearchView: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var quickQuery: String = ""
    @State private var quickResults: [SearchResult] = []
    @State private var searchTask: Task<Void, Never>?

    private var l10n: L10n { model.l10n }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                TextField(l10n.menuBarPlaceholder, text: $quickQuery, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...4)
                    .onChange(of: quickQuery) {
                        runQuickSearch()
                    }
                if !quickQuery.isEmpty {
                    Button {
                        quickQuery = ""
                        runQuickSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .padding(8)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))

            if quickResults.isEmpty {
                Text(model.sources.isEmpty ? l10n.menuBarEmptySources : l10n.noResultsTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .center)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(quickResults) { hit in
                            Button {
                                openInMainWindow(hit)
                            } label: {
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(hit.displayTitle)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text(hit.fileName)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(hit.documentType == .pdf ? l10n.shortPageBadge(hit.pageNumber) : l10n.photoBadge)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
                                        .foregroundStyle(Color.accentColor)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .frame(maxHeight: 280)
            }

            Divider()

            HStack {
                Button(l10n.menuBarOpenApp) {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                .buttonStyle(TactileButtonStyle())
                .controlSize(.small)

                Spacer()

                Text(l10n.menuBarFilesCount(model.stats.fileCount))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(width: 360)
        .task {
            await model.bootstrapIfNeeded()
            runQuickSearch()
        }
    }

    private func runQuickSearch() {
        let q = quickQuery
        searchTask?.cancel()
        searchTask = Task {
            quickResults = await model.quickSearch(query: q, filter: SearchFilter())
        }
    }

    private func openInMainWindow(_ result: SearchResult) {
        model.query = quickQuery
        model.performSearch()
        model.selectResult(result)
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "main")
    }
}
#endif
