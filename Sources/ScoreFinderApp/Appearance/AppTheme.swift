#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif
import SwiftUI

nonisolated enum AppTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

#if os(macOS)
    @MainActor
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
#endif

    var systemImage: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon.stars"
        }
    }

    @MainActor
    func applyToApplication() {
#if os(macOS)
        NSApp.appearance = nsAppearance
#endif
    }
}

struct ThemePreviewCard: View {
    let theme: AppTheme
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                previewSwatch
                    .frame(width: 96, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor : Color.primary.opacity(0.14),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )
                    .shadow(color: .black.opacity(isSelected ? 0.14 : 0.05), radius: 4, y: 2)

                Text(title)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
            }
            .padding(6)
            .background(
                isSelected ? Color.accentColor.opacity(0.08) : Color.clear,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(TactileButtonStyle())
        .animation(
            reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.16),
            value: isSelected
        )
    }

    @ViewBuilder
    private var previewSwatch: some View {
        switch theme {
        case .light:
            miniWindowMock(isDark: false)
        case .dark:
            miniWindowMock(isDark: true)
        case .system:
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    miniWindowMock(isDark: true)
                    miniWindowMock(isDark: false)
                        .mask(
                            HStack(spacing: 0) {
                                Rectangle().frame(width: geo.size.width / 2)
                                Spacer(minLength: 0)
                            }
                        )
                    Rectangle()
                        .fill(Color.primary.opacity(0.18))
                        .frame(width: 1)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
    }

    private func miniWindowMock(isDark: Bool) -> some View {
        let bg = isDark ? Color(white: 0.14) : Color(white: 0.96)
        let sidebar = isDark ? Color(white: 0.19) : Color(white: 0.90)
        let card = isDark ? Color(white: 0.24) : Color.white
        let line = isDark ? Color.white.opacity(0.28) : Color.black.opacity(0.18)

        return ZStack(alignment: .topLeading) {
            bg
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 28)
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 2.5) {
                            Circle().fill(Color.red.opacity(0.8)).frame(width: 4, height: 4)
                            Circle().fill(Color.yellow.opacity(0.8)).frame(width: 4, height: 4)
                            Circle().fill(Color.green.opacity(0.8)).frame(width: 4, height: 4)
                        }
                        .padding(.top, 5)
                        .padding(.leading, 5)
                    }

                VStack(alignment: .leading, spacing: 5) {
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(card)
                        .frame(height: 11)
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 1)
                                .fill(Color.accentColor.opacity(0.75))
                                .frame(width: 18, height: 4)
                                .padding(.leading, 4)
                        }

                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(card)
                        .frame(height: 24)
                        .overlay(alignment: .topLeading) {
                            VStack(alignment: .leading, spacing: 3) {
                                RoundedRectangle(cornerRadius: 1).fill(line).frame(width: 34, height: 3)
                                RoundedRectangle(cornerRadius: 1).fill(line.opacity(0.6)).frame(width: 22, height: 3)
                            }
                            .padding(4)
                        }
                }
                .padding(7)
            }
        }
    }
}
