import SwiftUI
import ZenithCore

/// Digits, backspace, + and −, with the save key bottom right.
struct NumberPad: View {
    let saveLabel: String
    let canSave: Bool
    let onKey: (String) -> Void
    let onSave: () -> Void
    @Environment(\.zenithColors) private var colors

    private static let rows = [
        ["1", "2", "3", AmountExpression.backspace],
        ["4", "5", "6", AmountExpression.plus],
        ["7", "8", "9", AmountExpression.minus],
    ]

    var body: some View {
        Grid(horizontalSpacing: ZenithSpacing.space2, verticalSpacing: ZenithSpacing.space2) {
            ForEach(Self.rows, id: \.self) { keys in
                GridRow { ForEach(keys, id: \.self, content: key) }
            }
            GridRow {
                key(".")
                key("0")
                Button(action: onSave) {
                    Image(systemName: "checkmark").frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
                .accessibilityLabel(saveLabel)
                .gridCellColumns(2)
            }
        }
        .font(.title2.weight(.semibold))
        // The keys are already large targets: larger digits would only push them off the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(ZenithSpacing.space3)
        .background(colors.surface)
    }

    private func key(_ key: String) -> some View {
        Button {
            onKey(key)
        } label: {
            Group {
                if key == AmountExpression.backspace {
                    Image(systemName: "delete.left")
                } else {
                    Text(key == AmountExpression.minus ? "−" : key)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(colors.surfaceRaised, in: .rect(cornerRadius: ZenithRadius.medium))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(colors.ink)
        .accessibilityLabel(Self.spoken(key))
    }

    private static func spoken(_ key: String) -> String {
        switch key {
        case AmountExpression.backspace: "Backspace"
        case AmountExpression.plus: "Plus"
        case AmountExpression.minus: "Minus"
        case ".": "Decimal point"
        default: key
        }
    }
}

#Preview {
    NumberPad(saveLabel: "Save", canSave: true, onKey: { _ in }, onSave: {}).zenithTheme()
}
