#if os(macOS)
import ScoreFinderCore
import SwiftUI

struct SourcesSidebarView: View {
    @Bindable var model: AppModel
    @State private var showingErrorsPopover = false

    private var l10n: L10n { model.l10n }

    private var groupedSources: [(kind: SourceKind, items: [SourceFolder])] {
        let order: [SourceKind] = [.iCloudDrive, .googleDrive, .custom]
        return order.compactMap { kind in
            let items = model.sources.filter { $0.kind == kind }
            return items.isEmpty ? nil : (kind, items)
        }
    }

    var body: some View {
        List {
            Section {
                allFilesRow
            }

            ForEach(groupedSources, id: \.kind) { group in
                Section(l10n.sourceKindTitle(group.kind)) {
                    if group.items.count > 1 {
                        kindAllRow(group.kind)
                    }

                    ForEach(group.items) { source in
                        sourceRow(source)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            indexingFooter
        }
    }

    private var allFilesRow: some View {
        let isSelected = model.filter.sourceKind == nil && model.filter.sourceID == nil
        return Button {
            model.filter.sourceKind = nil
            model.filter.sourceID = nil
            model.performSearch()
        } label: {
            Label(l10n.allFiles, systemImage: "tray.full")
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    isSelected ? Color.accentColor.opacity(0.14) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
    }

    private func kindAllRow(_ kind: SourceKind) -> some View {
        let isSelected = model.filter.sourceKind == kind && model.filter.sourceID == nil
        let iconName = kind == .custom ? "laptopcomputer" : kind.systemImage
        return Button {
            if isSelected {
                model.filter.sourceKind = nil
            } else {
                model.filter.sourceKind = kind
                model.filter.sourceID = nil
            }
            model.performSearch()
        } label: {
            Label(l10n.allInSourceKind(kind), systemImage: iconName)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    isSelected ? Color.accentColor.opacity(0.14) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
    }

    private func sourceRow(_ source: SourceFolder) -> some View {
        let isSelected = model.filter.sourceID == source.id
        let isWhole = model.isWholeCloudRoot(source)
        let iconName = isWhole ? source.kind.systemImage : "folder"

        return Button {
            if isSelected {
                model.filter.sourceID = nil
            } else {
                model.filter.sourceID = source.id
                model.filter.sourceKind = nil
            }
            model.performSearch()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .font(.subheadline)
                    .foregroundStyle(
                        isSelected ? Color.accentColor : (source.isEnabled ? Color.secondary : Color.secondary.opacity(0.45))
                    )
                    .frame(width: 18)

                Text(model.cleanDisplayName(for: source))
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(source.isEnabled ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                if model.progress.isRunning && model.progress.currentSourceID == source.id {
                    ProgressView()
                        .controlSize(.mini)
                } else if !source.isEnabled {
                    Text(l10n.hiddenFolderTag)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                isSelected ? Color.accentColor.opacity(0.14) : Color.clear,
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
        .contextMenu {
            Button(source.isEnabled ? l10n.hideInSearch : l10n.showInSearch) {
                Task { await model.toggleSourceEnabled(source) }
            }
#if os(macOS)
            Button(l10n.revealInFinder) {
                model.revealInFinder(path: source.path)
            }
#endif
            Divider()
            Button(l10n.removeFolderFromIndex, role: .destructive) {
                Task { await model.removeSource(source) }
            }
        }
    }

    private var indexingFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()

            if model.progress.isRunning {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        if let folder = model.progress.currentFolderName {
                            Text(model.progress.isDownloadingFromCloud ? "«\(folder)»: загрузка..." : "«\(folder)»: индексация...")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                        } else {
                            Text(model.progress.isDownloadingFromCloud ? l10n.downloadingFromCloud : l10n.indexingInProgress)
                                .font(.caption.weight(.medium))
                        }
                        Spacer()
                        Button(l10n.stopLabel) {
                            model.cancelIndexing()
                        }
                        .buttonStyle(TactileButtonStyle())
                        .controlSize(.mini)
                    }

                    if model.progress.totalFiles > 0 {
                        let totalOverall = model.progress.totalFiles + model.progress.skippedUnchanged
                        let currentOverall = min(totalOverall, model.progress.processedFiles + model.progress.skippedUnchanged)
                        HStack(spacing: 6) {
                            ProgressView(value: model.progress.fractionCompleted)
                                .progressViewStyle(.linear)
                            Text("\(currentOverall)/\(totalOverall)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let fileName = model.progress.currentFileName {
                        HStack(spacing: 4) {
                            Text(fileName)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if let page = model.progress.currentPage,
                               let total = model.progress.totalPagesInCurrentFile, total > 1 {
                                Text("(\(page)/\(total))")
                                    .monospacedDigit()
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(l10n.indexSummary(files: model.stats.fileCount, pages: model.stats.pageCount))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        if model.stats.ocrPageCount > 0 {
                            Text(l10n.ocrSummary(pages: model.stats.ocrPageCount))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }

                    Spacer()

                    if !model.storedErrors.isEmpty || !model.progress.errors.isEmpty {
                        let count = max(model.storedErrors.count, model.progress.errors.count)
                        Button {
                            showingErrorsPopover.toggle()
                        } label: {
                            Label("\(count)", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                        .popover(isPresented: $showingErrorsPopover) {
                            errorsPopoverContent
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial)
    }

    private var errorsPopoverContent: some View {
        let items = model.progress.errors.isEmpty ? model.storedErrors : model.progress.errors
        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.fileErrorsTitle)
                .font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.fileName)
                                .font(.caption.weight(.semibold))
                            Text(item.message)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Divider()
                    }
                }
            }
            .frame(maxHeight: 240)
        }
        .padding()
        .frame(width: 340)
    }
}
#endif
