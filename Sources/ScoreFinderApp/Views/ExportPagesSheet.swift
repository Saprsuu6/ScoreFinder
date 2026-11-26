#if os(macOS)
import ScoreFinderCore
import SwiftUI

struct ExportPagesSheet: View {
    @Bindable var model: AppModel
    let result: SearchResult
    @Environment(\.dismiss) private var dismiss

    @State private var fromPage: Int
    @State private var toPage: Int

    private var l10n: L10n { model.l10n }

    init(model: AppModel, result: SearchResult, initialPage: Int) {
        self.model = model
        self.result = result
        let total = max(1, result.totalPages)
        let clamped = max(1, min(total, initialPage))
        _fromPage = State(initialValue: clamped)
        _toPage = State(initialValue: clamped)
    }

    private var maxPage: Int {
        max(1, result.totalPages)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(l10n.exportSheetTitle)
                .font(.title3.weight(.semibold))

            Text(l10n.exportSheetFileSummary(name: result.fileName, total: maxPage))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack(spacing: 16) {
                Stepper(l10n.fromPageStepper(fromPage), value: $fromPage, in: 1...maxPage)
                    .onChange(of: fromPage) {
                        if toPage < fromPage { toPage = fromPage }
                    }

                Stepper(l10n.toPageStepper(toPage), value: $toPage, in: fromPage...maxPage)
            }

            HStack(spacing: 8) {
                Button(l10n.onlyPageButton(fromPage)) {
                    toPage = fromPage
                }
                .buttonStyle(TactileButtonStyle())
                .controlSize(.small)

                if fromPage + 1 <= maxPage {
                    Button(l10n.twoPagesButton(fromPage)) {
                        toPage = fromPage + 1
                    }
                    .buttonStyle(TactileButtonStyle())
                    .controlSize(.small)
                }

                if fromPage + 2 <= maxPage {
                    Button(l10n.threePagesButton(fromPage)) {
                        toPage = fromPage + 2
                    }
                    .buttonStyle(TactileButtonStyle())
                    .controlSize(.small)
                }
            }

            HStack {
                Spacer()
                Button(l10n.cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(l10n.savePDFButton) {
                    let range = min(fromPage, toPage)...max(fromPage, toPage)
                    dismiss()
                    model.exportPages(from: result, range: range)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
    }
}
#endif
