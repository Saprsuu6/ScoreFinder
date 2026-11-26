#if os(macOS)
import AppKit
import ScoreFinderCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct ScoreFinderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("ScoreFinder", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 960, minHeight: 620)
                .preferredColorScheme(model.theme.colorScheme)
                .task {
                    await model.bootstrapIfNeeded()
                }
        }
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(after: .textEditing) {
                Button(model.l10n.searchMenuCommand) {
                    model.requestSearchFocus()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button(model.l10n.quickSearchCommand) {
                    model.requestSearchFocus()
                }
                .keyboardShortcut("k", modifiers: .command)
            }

            CommandGroup(after: .sidebar) {
                Button(model.l10n.updateIndexCommand) {
                    model.startIndexing(forceReindex: false)
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.progress.isRunning || model.sources.isEmpty)

                Button(model.l10n.exportPagesCommand) {
                    model.openExportSheetForCurrentResult()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(model.selectedResult?.documentType != .pdf)
            }

            CommandGroup(replacing: .help) {
                Button(model.l10n.helpMenuTitle) {
                    model.showingHelpSheet = true
                }
                .keyboardShortcut("?", modifiers: .command)
            }
        }

        Settings {
            SettingsView(model: model)
                .preferredColorScheme(model.theme.colorScheme)
        }

        MenuBarExtra("ScoreFinder", systemImage: "music.note.list") {
            MenuBarSearchView(model: model)
                .preferredColorScheme(model.theme.colorScheme)
        }
        .menuBarExtraStyle(.window)
    }
}
#elseif os(iOS)
import ScoreFinderCore
import SwiftUI

@main
struct ScoreFinderApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            IOSMainView(model: model)
                .preferredColorScheme(model.theme.colorScheme)
                .task {
                    await model.bootstrapIfNeeded()
                }
        }
    }
}
#endif
