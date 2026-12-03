#if DEBUG
import SwiftUI

/// Port of the Android `TypeSpecimenPreview`.
struct TypeSpecimen: View {
    @Environment(\.zenithColors) private var colors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ZenithSpacing.space3) {
                Text("Display 40/46").zenithStyle(.display)
                Text("Heading 24/30").zenithStyle(.heading)
                Text("Subheading 18/26").zenithStyle(.subheading)
                Text("Body 15/22 for paragraphs and form labels.").zenithStyle(.body)
                Text("Body strong 15/22").zenithStyle(.bodyStrong)
                Text("Caption 12/16 for timestamps and helpers").zenithStyle(.caption)
                Text("Tabular figures: the amounts below should line up on the right.").zenithStyle(.caption)
                ForEach(["1,234.50", "10,070", "123,456", "420"], id: \.self) { amount in
                    // Stacks when the text is too large for one line, so no amount is clipped or broken.
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("Transaction").zenithStyle(.body).fixedSize()
                            Spacer()
                            Text(amount).zenithStyle(.numeric).fixedSize()
                        }
                        VStack(alignment: .trailing) {
                            Text("Transaction").zenithStyle(.body)
                            Text(amount).zenithStyle(.numeric)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(ZenithSpacing.space4)
        }
        .background(colors.surface)
        .navigationTitle("Type")
    }
}

#Preview("Type specimen") {
    TypeSpecimen().zenithTheme()
}

#Preview("Type specimen, largest text") {
    TypeSpecimen()
        .zenithTheme()
        .dynamicTypeSize(.accessibility5)
}
#endif
