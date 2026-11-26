import ScoreFinderCore
import SwiftUI

struct TactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(
                reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.14),
                value: configuration.isPressed
            )
    }
}

struct SourceBadgeView: View {
    let kind: SourceKind
    let title: String

    var body: some View {
        Label(title, systemImage: kind.systemImage)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Color.accentColor.opacity(0.12), in: Capsule())
            .foregroundStyle(Color.accentColor)
    }
}

func highlightedSnippetAttributedString(_ snippet: String) -> AttributedString {
    var result = AttributedString()
    var remaining = snippet[...]

    while let start = remaining.firstIndex(of: "«") {
        let prefix = remaining[..<start]
        if !prefix.isEmpty {
            result.append(AttributedString(String(prefix)))
        }
        let afterStart = remaining.index(after: start)
        if let end = remaining[afterStart...].firstIndex(of: "»") {
            let highlighted = remaining[afterStart..<end]
            var piece = AttributedString(String(highlighted))
            piece.font = .caption.weight(.semibold)
            piece.foregroundColor = .primary
            piece.backgroundColor = Color.accentColor.opacity(0.22)
            result.append(piece)
            remaining = remaining[remaining.index(after: end)...]
        } else {
            result.append(AttributedString(String(remaining[start...])))
            remaining = remaining[remaining.endIndex...]
        }
    }

    if !remaining.isEmpty {
        result.append(AttributedString(String(remaining)))
    }
    return result
}
