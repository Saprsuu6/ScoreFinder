#if os(macOS)
import ScoreFinderCore
import SwiftUI

struct SearchResultsView: View {
    @Bindable var model: AppModel
    @FocusState private var isSearchFocused: Bool

    private var l10n: L10n { model.l10n }
    private var trimmedQuery: String { model.query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            searchHeader
            Divider()
            resultsBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: model.searchFocusTrigger) {
            isSearchFocused = true
        }
        .onAppear {
            isSearchFocused = true
        }
    }

    private var searchHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)

                TextField(l10n.searchPlaceholder, text: $model.query, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .lineLimit(1...5)
                    .focused($isSearchFocused)
                    .onChange(of: model.query) {
                        model.performSearch()
                    }
                    .onSubmit {
#if os(macOS)
                        if let selected = model.selectedResult {
                            model.openInDefaultApp(selected)
                        }
#endif
                    }

                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                        model.performSearch()
                        isSearchFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack(spacing: 6) {
                formatChip(title: l10n.formatAll, type: nil)
                formatChip(title: l10n.formatPDF, type: .pdf)
                formatChip(title: l10n.formatImages, type: .image)

                Spacer(minLength: 4)

                if !model.filter.isEmpty {
                    Button(l10n.resetFilter) {
                        model.filter = SearchFilter()
                        model.performSearch()
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.accentColor)
                } else {
                    Text(statusLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button {
                    model.showingHelpSheet = true
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(l10n.helpMenuTooltip)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var statusLabel: String {
        if trimmedQuery.isEmpty {
            return model.results.isEmpty ? l10n.indexEmptyStatus : l10n.recentFilesCount(model.results.count)
        }
        return l10n.matchesCount(model.results.count)
    }

    private func formatChip(title: String, type: DocumentType?) -> some View {
        let isSelected = model.filter.documentType == type
        return Button {
            model.filter.documentType = type
            model.performSearch()
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(
                    isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06),
                    in: Capsule()
                )
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
        }
        .buttonStyle(TactileButtonStyle())
    }

    @ViewBuilder
    private var resultsBody: some View {
        if model.results.isEmpty && !trimmedQuery.isEmpty {
            ContentUnavailableView {
                Label(l10n.noResultsTitle, systemImage: "magnifyingglass")
            } description: {
                Text(l10n.noResultsDescription)
            } actions: {
                Button {
                    model.showingHelpSheet = true
                } label: {
                    Label(l10n.helpSearchTipsButton, systemImage: "lightbulb")
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.results.isEmpty {
            ContentUnavailableView {
                Label(l10n.runIndexingTitle, systemImage: "doc.text.magnifyingglass")
            } description: {
                Text(l10n.runIndexingDescription)
            } actions: {
                Button {
                    model.showingHelpSheet = true
                } label: {
                    Label(l10n.helpSearchTipsButton, systemImage: "lightbulb")
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(selection: Binding(
                get: { model.selectedResultID },
                set: { newID in
                    if let newID, let hit = model.results.first(where: { $0.id == newID }) {
                        model.selectResult(hit)
                    }
                }
            )) {
                ForEach(model.results) { result in
                    ResultRowView(
                        result: result,
                        isSelected: result.id == model.selectedResultID,
                        showSnippet: !trimmedQuery.isEmpty,
                        l10n: l10n
                    )
                    .tag(result.id)
                    .onTapGesture {
                        model.selectResult(result)
                    }
#if os(macOS)
                    .onTapGesture(count: 2) {
                        model.selectResult(result)
                        model.openInDefaultApp(result)
                    }
#endif
                    .contextMenu {
#if os(macOS)
                        Button(l10n.openInPreview) {
                            model.openInDefaultApp(result)
                        }
                        if result.documentType == .pdf {
                            Button(l10n.openSinglePageInPreview(result.pageNumber)) {
                                model.selectResult(result)
                                model.openCurrentPageOnlyInPreview()
                            }
                            Button(l10n.exportPagesCommand) {
                                model.selectResult(result)
                                model.openExportSheetForCurrentResult()
                            }
                        }
                        Button(l10n.revealInFinder) {
                            model.revealInFinder(path: result.filePath)
                        }
#endif
                        Button(l10n.copyMenuTitle(fileName: result.fileName, page: result.pageNumber)) {
                            model.selectResult(result)
                            model.copyReference(for: result)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .onKeyPress(.upArrow) {
                model.selectPreviousResult()
                return .handled
            }
            .onKeyPress(.downArrow) {
                model.selectNextResult()
                return .handled
            }
        }
    }
}

private struct ResultRowView: View {
    let result: SearchResult
    let isSelected: Bool
    let showSnippet: Bool
    let l10n: L10n

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(result.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Spacer(minLength: 6)

                pageBadge
            }

            HStack(spacing: 5) {
                Image(systemName: result.sourceKind.systemImage)
                    .font(.caption2)
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)

                Text(result.fileName)
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.primary.opacity(0.85) : Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                if result.ocrUsed || result.matchKind == .fuzzy || result.matchKind == .outline {
                    Text(secondaryTag)
                        .font(.caption2)
                        .foregroundStyle(isSelected ? Color.primary.opacity(0.8) : Color.secondary)
                }
            }

            if showSnippet && !result.snippet.isEmpty {
                Text(highlightedSnippetAttributedString(result.snippet))
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.primary.opacity(0.85) : Color.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var secondaryTag: String {
        if result.matchKind == .fuzzy {
            return l10n.matchKindTitle(.fuzzy)
        }
        if result.ocrUsed {
            return "OCR"
        }
        return l10n.matchKindTitle(result.matchKind)
    }

    @ViewBuilder
    private var pageBadge: some View {
        if result.documentType == .pdf {
            Text(l10n.shortPageBadge(result.pageNumber))
                .font(.caption.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    isSelected ? Color.white.opacity(0.22) : Color.accentColor.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .foregroundStyle(isSelected ? Color.white : Color.accentColor)
        } else {
            Text(l10n.photoBadge)
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    isSelected ? Color.white.opacity(0.18) : Color.primary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .foregroundStyle(isSelected ? Color.white : .secondary)
        }
    }
}
#endif
