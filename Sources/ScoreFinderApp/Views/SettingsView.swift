#if os(macOS)
import ScoreFinderCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var languagesText: String = ""

    private var l10n: L10n { model.l10n }

    var body: some View {
        Form {
            Section(l10n.settingsAppearanceSection) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(l10n.settingsThemeLabel)
                        .font(.subheadline.weight(.medium))

                    HStack(spacing: 12) {
                        ForEach(AppTheme.allCases) { item in
                            ThemePreviewCard(
                                theme: item,
                                title: l10n.themeTitle(item),
                                isSelected: model.theme == item
                            ) {
                                model.theme = item
                            }
                        }
                    }
                }
                .padding(.vertical, 4)

                Picker(l10n.settingsLanguageLabel, selection: $model.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(l10n.languageTitle(lang)).tag(lang)
                    }
                }
            }

            Section(l10n.settingsCloudSection) {
                Toggle(l10n.settingsAutoDownload, isOn: $model.options.autoDownloadCloudFiles)

                Stepper(
                    l10n.settingsDownloadTimeout(Int(model.options.cloudDownloadTimeoutSeconds)),
                    value: $model.options.cloudDownloadTimeoutSeconds,
                    in: 15...300,
                    step: 15
                )

                Toggle(l10n.settingsAutoWatch, isOn: $model.autoWatchEnabled)
            }

            Section(l10n.settingsOCRSection) {
                Stepper(
                    l10n.settingsMaxFileSize(model.options.maxFileSizeMB),
                    value: $model.options.maxFileSizeMB,
                    in: 20...1000,
                    step: 20
                )

                Stepper(
                    l10n.settingsConcurrency(model.options.maxConcurrentFiles),
                    value: $model.options.maxConcurrentFiles,
                    in: 1...4
                )

                VStack(alignment: .leading, spacing: 4) {
                    TextField(l10n.settingsOCRLanguagesLabel, text: $languagesText)
                        .onChange(of: languagesText) {
                            let parsed = languagesText
                                .split(separator: ",")
                                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                .filter { !$0.isEmpty }
                            if !parsed.isEmpty {
                                model.options.ocrLanguages = parsed
                            }
                        }
                    Text(l10n.settingsOCRLanguagesHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(l10n.settingsIndexSection) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.settingsFilesIndexed(model.stats.fileCount))
                        Text(l10n.settingsPagesIndexed(total: model.stats.pageCount, ocr: model.stats.ocrPageCount))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(l10n.settingsRebuildButton) {
                        model.rebuildIndexFromScratch()
                    }
                    .buttonStyle(TactileButtonStyle())
                    .disabled(model.progress.isRunning || model.sources.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 520)
        .onAppear {
            languagesText = model.options.ocrLanguages.joined(separator: ", ")
        }
    }
}
#endif
