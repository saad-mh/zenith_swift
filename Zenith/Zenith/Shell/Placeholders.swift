import SwiftUI

// Stand-ins until the M2 screens land. Each links where the real screen will.

/// Stands for a real person until the People screen lists them.
private let samplePayee = UUID()
private let sampleTransaction = UUID()

struct RouteDestination: View {
    let route: Route
    @Environment(Router.self) private var router

    var body: some View {
        switch route {
        case .budgets:
            PlaceholderList(title: "Budgets") {}
        case .transactions:
            PlaceholderList(title: "Transactions") {
                Button("Edit sample") { router.addRequest = .edit(sampleTransaction) }
                Button("Repeat sample") { router.addRequest = .repeating(sampleTransaction) }
            }
        case .people:
            PlaceholderList(title: "People") {
                NavigationLink("Sample person", value: Route.payeeDetails(samplePayee))
            }
        case .payeeDetails:
            PlaceholderList(title: "Person") {}
        case .categories:
            PlaceholderList(title: "Categories") {
                NavigationLink("Default category", value: Route.settings(.defaultCategory))
            }
        case .settings(let page):
            PlaceholderList(title: page.title) {}
        }
    }
}

struct OverviewPlaceholder: View {
    var body: some View {
        PlaceholderList(title: "Overview") {
            NavigationLink("Transactions", value: Route.transactions)
            NavigationLink("People", value: Route.people)
        }
    }
}

struct InsightsPlaceholder: View {
    var body: some View {
        PlaceholderList(title: "Insights") {
            NavigationLink("Budgets", value: Route.budgets)
            NavigationLink("People", value: Route.people)
            NavigationLink("Categories", value: Route.categories)
        }
    }
}

struct SettingsPlaceholder: View {
    var body: some View {
        PlaceholderList(title: "Settings") {
            Section {
                NavigationLink("Categories", value: Route.categories)
                NavigationLink("People", value: Route.people)
                NavigationLink("Budgets", value: Route.budgets)
            }
            Section {
                ForEach(SettingsPage.allCases, id: \.self) { page in
                    NavigationLink(page.title, value: Route.settings(page))
                }
            }
            #if DEBUG
            Section("Debug") {
                NavigationLink("Swatches") { SwatchScreen() }
                NavigationLink("Type") { TypeSpecimen() }
                NavigationLink("Components") { ComponentGallery() }
            }
            #endif
        }
    }
}

struct AddPlaceholder: View {
    let request: AddRequest
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlaceholderList(title: request.title) {}
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                }
        }
    }
}

private struct PlaceholderList<Rows: View>: View {
    let title: String
    @ViewBuilder let rows: Rows
    @Environment(\.zenithColors) private var colors

    var body: some View {
        List {
            rows.listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle(title)
    }
}
