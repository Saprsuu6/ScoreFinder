#if os(macOS)
import ScoreFinderCore
import SwiftUI

struct WelcomeOnboardingView: View {
    @Bindable var model: AppModel

    private var l10n: L10n { model.l10n }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 24) {
                Spacer(minLength: 16)

                headerBlock
                sourcesCardsSection

                Button {
                    model.showingHelpSheet = true
                } label: {
                    Label(l10n.helpSearchTipsButton, systemImage: "questionmark.circle")
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)

                Spacer(minLength: 24)
            }
            .frame(maxWidth: 580)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            topControls
                .padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var topControls: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        model.language = lang
                    } label: {
                        HStack {
                            Text(l10n.languageTitle(lang))
                            if model.language == lang {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "globe")
                    .font(.body)
                    .frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(l10n.languageMenuTooltip)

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
                Image(systemName: model.theme.systemImage)
                    .font(.body)
                    .frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(l10n.themeMenuTooltip)

            Button {
                model.showingHelpSheet = true
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.body)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .help(l10n.helpMenuTooltip)
        }
    }

    private var headerBlock: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 72, height: 72)

                Image(systemName: "music.note.list")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }

            Text("ScoreFinder")
                .font(.largeTitle.weight(.bold))

            Text(l10n.welcomeSubtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
        }
    }

    private var sourcesCardsSection: some View {
        VStack(spacing: 12) {
            ForEach(model.discoveredCloudRoots) { root in
                cloudCard(root)
            }

            thisMacCard
        }
    }

    private func cloudCard(_ root: DiscoveredCloudRoot) -> some View {
        let parts = model.rootTitleParts(root)
        let entireTitle = root.kind == .iCloudDrive ? l10n.entireICloudButton : l10n.entireGoogleDriveButton

        return HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 44, height: 44)
                Image(systemName: root.kind.systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(parts.title)
                    .font(.headline)
                if let subtitle = parts.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Button(entireTitle) {
                    model.connectEntireCloudRoot(root)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)

                Button(l10n.chooseFoldersButton) {
                    model.pickFolder(startingAt: model.preferredPickerDirectory(for: root))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var thisMacCard: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
                    .frame(width: 44, height: 44)
                Image(systemName: "laptopcomputer")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l10n.sourceKindTitle(.custom))
                    .font(.headline)
                Text(l10n.thisMacSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            Button(l10n.chooseFoldersButton) {
#if os(macOS)
                model.pickFolder(startingAt: FileManager.default.homeDirectoryForCurrentUser.path)
#endif
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}
#endif
