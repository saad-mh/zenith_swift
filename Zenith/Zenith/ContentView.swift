import SwiftUI

struct ContentView: View {
    @Environment(\.zenithColors) private var colors

    var body: some View {
        NavigationStack {
            Text("Zenith")
                .foregroundStyle(colors.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(colors.surface)
            #if DEBUG
                .toolbar {
                    NavigationLink("Swatches") { SwatchScreen() }
                    NavigationLink("Type") { TypeSpecimen() }
                }
            #endif
        }
    }
}

#Preview {
    ContentView().zenithTheme()
}
