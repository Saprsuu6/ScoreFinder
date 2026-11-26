#if os(macOS)
import ScoreFinderCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l10n: L10n { model.l10n }

    var body: some View {
        Group {
            if model.sources.isEmpty {
                WelcomeOnboardingView(model: model)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
            } else {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    SourcesSidebarView(model: model)
                        .navigationSplitViewColumnWidth(min: 220, ideal: 245, max: 300)
                } content: {
                    SearchResultsView(model: model)
                        .navigationSplitViewColumnWidth(min: 330, ideal: 390, max: 500)
                } detail: {
                    DocumentPreviewView(model: model)
                }
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        addFolderMenu
                        refreshButton
                        helpButton
                        themeMenu
                    }
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .animation(
            reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.2),
            value: model.sources.isEmpty
        )
        .sheet(isPresented: $model.showingHelpSheet) {
            HelpGuideSheet(model: model)
        }
#if os(macOS)
        .sheet(isPresented: $model.showingExportSheet) {
            if let result = model.selectedResult, result.documentType == .pdf {
                ExportPagesSheet(
                    model: model,
                    result: result,
                    initialPage: model.previewPageNumber
                )
            }
        }
#endif
        .alert(
            "ScoreFinder",
            isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { if !$0 { model.alertMessage = nil } }
            )
        ) {
            Button(l10n.ok, role: .cancel) {
                model.alertMessage = nil
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    private var addFolderMenu: some View {
        Menu {
            ForEach(model.discoveredCloudRoots) { root in
                let title = model.rootTitleParts(root).title
                Section(title) {
                    Button {
                        model.pickFolder(startingAt: model.preferredPickerDirectory(for: root))
                    } label: {
                        Label(l10n.chooseFoldersButton, systemImage: "folder.badge.plus")
                    }

                    Button {
                        model.connectEntireCloudRoot(root)
                    } label: {
                        Label(l10n.connectEntireCloudMenu(root.kind), systemImage: root.kind.systemImage)
                    }
                }
            }

            Section(l10n.sourceKindTitle(.custom)) {
                Button {
#if os(macOS)
                    model.pickFolder(startingAt: FileManager.default.homeDirectoryForCurrentUser.path)
#endif
                } label: {
                    Label(l10n.chooseFoldersButton, systemImage: "laptopcomputer")
                }
            }
        } label: {
            Label(l10n.addFolderTooltip, systemImage: "plus")
        }
        .help(l10n.addFolderTooltip)
    }

    @ViewBuilder
    private var refreshButton: some View {
        if model.progress.isRunning {
            Button {
                model.cancelIndexing()
            } label: {
                Label(l10n.stopLabel, systemImage: "stop.circle")
            }
            .help(l10n.stopLabel)
        } else {
            Button {
                model.startIndexing(forceReindex: false)
            } label: {
                Label(l10n.refreshIndexLabel, systemImage: "arrow.clockwise")
            }
            .help(l10n.updateIndexCommand)
        }
    }

    private var helpButton: some View {
        Button {
            model.showingHelpSheet = true
        } label: {
            Label(l10n.helpMenuTooltip, systemImage: "questionmark.circle")
        }
        .help(l10n.helpMenuTooltip)
    }

    private var themeMenu: some View {
        Menu {
            ForEach(AppTheme.allCases) { item in
                Button {
                    model.theme = item
                } label: {
                    HStack {
                        Label(l10n.themeTitle(item), systemImage: item.systemImage)
                        if model.theme == item {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Label(l10n.themeMenuTooltip, systemImage: model.theme.systemImage)
        }
        .help(l10n.themeMenuTooltip)
    }
}
#endif
