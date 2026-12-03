import SwiftUI
import ZenithCore

private enum EditorTarget: Identifiable {
    case new(TxnType)
    case existing(ZenithCore.Category)

    var id: String {
        switch self {
        case .new(let type): type.rawValue
        case .existing(let category): category.id.uuidString
        }
    }
}

/// Spending and income categories with what the month put in each.
struct CategoriesScreen: View {
    @State private var model = CategoriesModel()
    @State private var editing: EditorTarget?
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.zenithColors) private var colors

    var body: some View {
        @Bindable var model = model
        List {
            Group {
                if model.failed && model.state != nil { StaleNotice() }
                Section {
                    NavigationLink("Default category", value: Route.settings(.defaultCategory))
                }
                if let state = model.state {
                    Section {
                        MonthSelector(
                            label: formatDate(state.period.startDate, "MMM yyyy", calendar: .zenith),
                            nextEnabled: model.monthsBack > 0,
                            onPrevious: { model.showMonth(model.monthsBack + 1) },
                            onNext: { model.showMonth(model.monthsBack - 1) }
                        )
                        .frame(maxWidth: .infinity)
                        Picker("Kind", selection: $model.type) {
                            Text("Spending").tag(TxnType.expense)
                            Text("Income").tag(TxnType.income)
                        }
                        .pickerStyle(.segmented)
                    }
                    Section {
                        ForEach(state.rows(model.type)) { row in
                            Button {
                                editing = .existing(row.category)
                            } label: {
                                CategoryListRow(row: row)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .overlay {
            if model.failed && model.state == nil {
                ContentUnavailableView("Couldn't load your categories", systemImage: "exclamationmark.triangle")
            }
        }
        .navigationTitle("Categories")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add category", systemImage: "plus") { editing = .new(model.type) }
                    .disabled(model.state == nil)
            }
        }
        .sheet(item: $editing) { target in
            let all = model.state?.categories ?? []
            switch target {
            case .new(let type): CategoryEditor(category: nil, type: type, all: all)
            case .existing(let category): CategoryEditor(category: category, type: category.txnType, all: all)
            }
        }
        .reloadsFromStore(id: [model.monthsBack, preferences.monthStartDay]) {
            await model.load(from: $0, monthStartDay: preferences.monthStartDay)
        }
    }
}

private struct CategoryListRow: View {
    let row: CategoryRow
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: ZenithSpacing.space2))
            : AnyLayout(HStackLayout(spacing: ZenithSpacing.space3))
        layout {
            CategoryIcon(key: row.category.emoji, name: row.category.name)
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                HStack {
                    Text(row.category.name).zenithStyle(.bodyStrong)
                    ColorDot(hex: row.category.colorHex)
                }
                if row.category.isDefault { Text("Built-in").zenithStyle(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            AmountText(paise: row.total).layoutPriority(1)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A category's own colour. Decorative.
private struct ColorDot: View {
    let hex: String
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 10

    var body: some View {
        Circle().fill(Color(storedHex: hex)).frame(width: side, height: side).accessibilityHidden(true)
    }
}

extension Color {
    /// "#RRGGBB" as stored; grey when it is anything else.
    init(storedHex: String) {
        let value = UInt32(storedHex.dropFirst(), radix: 16) ?? 0x9E9E9E
        self.init(
            red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// Add, or rename, restyle, merge and archive. A nil `category` is a new one.
private struct CategoryEditor: View {
    let category: ZenithCore.Category?
    let type: TxnType
    /// Every category, for the name check and the merge targets.
    let all: [ZenithCore.Category]
    @State private var draft: CategoryDraft
    @State private var mergeTarget: UUID?
    @State private var confirming: Confirmation?
    @State private var saving = false
    @State private var failed = false
    @Environment(\.zenithStore) private var store
    @Environment(\.zenithColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 44

    private enum Confirmation { case merge, archive }

    init(category: ZenithCore.Category?, type: TxnType, all: [ZenithCore.Category]) {
        self.category = category
        self.type = type
        self.all = all
        _draft = State(initialValue: category.map(CategoryDraft.init) ?? CategoryDraft())
    }

    private var peers: [ZenithCore.Category] { all.filter { $0.txnType == type && !$0.isDeleted } }
    private var targets: [ZenithCore.Category] { peers.filter { $0.id != category?.id } }
    private var targetName: String { targets.first { $0.id == mergeTarget }?.name ?? "" }
    private var problem: String? { nameProblem(draft.name, existing: peers, selfId: category?.id) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Name", text: $draft.name)
                        if !draft.name.isEmpty, let problem {
                            Text(problem).zenithStyle(.caption).foregroundStyle(colors.negative)
                        }
                    }
                    Section("Icon") { icons }
                    Section("Colour") { swatches }
                    if let category { lifecycle(category) }
                }
                .listRowBackground(colors.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle(category == nil ? "Add category" : "Edit category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        write { try await $0.saveCategory(draft, type: type, replacing: category?.id) }
                    }
                    .disabled(problem != nil || saving)
                }
            }
            .alert("Couldn't save the change", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private var icons: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: side))]) {
            ForEach(CategoryIconOption.all, id: \.key) { option in
                choice(option.label, selected: draft.icon == option.key) {
                    draft.icon = option.key
                } content: {
                    Image(systemName: option.symbol)
                }
            }
        }
    }

    private var swatches: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: side))]) {
            ForEach(categoryColors, id: \.hex) { color in
                choice(color.name, selected: draft.colorHex == color.hex) {
                    draft.colorHex = color.hex
                } content: {
                    Circle().fill(Color(storedHex: color.hex)).padding(ZenithSpacing.space2)
                }
            }
        }
    }

    private func choice(
        _ label: String, selected: Bool, pick: @escaping () -> Void, @ViewBuilder content: () -> some View
    ) -> some View {
        Button(action: pick) {
            content()
                .frame(width: side, height: side)
                // A ring as well as the fill, so the choice does not rest on colour.
                .background(selected ? colors.surfaceSunken : .clear, in: .circle)
                .overlay(Circle().strokeBorder(selected ? colors.ink : .clear, lineWidth: 2))
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(colors.ink)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private func lifecycle(_ category: ZenithCore.Category) -> some View {
        if category.isDefault {
            Text("The built-in category can't be merged or archived.").zenithStyle(.caption)
        } else {
            Section {
                Picker("Merge into", selection: $mergeTarget) {
                    Text("Choose").tag(UUID?.none)
                    ForEach(targets) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                Button("Merge") { confirming = .merge }.disabled(mergeTarget == nil || saving)
                    .confirmationDialog(
                        "Merge \(category.name) into \(targetName)?", isPresented: showing(.merge),
                        titleVisibility: .visible
                    ) {
                        Button("Merge", role: .destructive) {
                            guard let mergeTarget else { return }
                            write { try await $0.mergeCategory(category.id, into: mergeTarget) }
                        }
                    } message: {
                        Text("Every entry and budget in \(category.name) moves to \(targetName). Where both have a budget for a month, \(targetName)'s is kept. This cannot be undone.")
                    }
            }
            Section {
                Button("Archive", role: .destructive) { confirming = .archive }.disabled(saving)
                    .confirmationDialog(
                        "Archive \(category.name)?", isPresented: showing(.archive), titleVisibility: .visible
                    ) {
                        Button("Archive", role: .destructive) {
                            write { try await $0.archiveCategory(category.id) }
                        }
                    } message: {
                        Text("It can't be picked any more. Past entries keep it.")
                    }
            }
        }
    }

    private func showing(_ confirmation: Confirmation) -> Binding<Bool> {
        Binding(get: { confirming == confirmation }, set: { if !$0 { confirming = nil } })
    }

    private func write(_ change: @escaping (ZenithStore) async throws -> Void) {
        guard let store, !saving else { return }
        saving = true
        Task {
            do {
                try await change(store)
                dismiss()
            } catch {
                saving = false
                failed = true
            }
        }
    }
}
