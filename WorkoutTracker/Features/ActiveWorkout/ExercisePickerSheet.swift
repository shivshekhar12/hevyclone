import SwiftUI

/// Multi-select exercise picker backed by the real catalog (GRDB). Used by the
/// active workout to add exercises mid-session. Returns the chosen ids via the
/// `onAdd` closure.
struct ExercisePickerSheet: View {
    @Environment(\.db) private var db
    @Environment(\.dismiss) private var dismiss

    let onAdd: ([Int64]) -> Void

    @State private var items: [ExerciseRepository.ListItem] = []
    @State private var selection: Set<Int64> = []
    @State private var query = ""
    @State private var loadError: String?

    var body: some View {
        NavigationStack {
            Group {
                if let loadError {
                    ContentUnavailableView("Couldn't load exercises", systemImage: "exclamationmark.triangle", description: Text(loadError))
                } else {
                    List(items) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.body)
                                if !item.subtitle.isEmpty {
                                    Text(item.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if selection.contains(item.id) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { toggle(item.id) }
                    }
                    .listStyle(.plain)
                }
            }
            .searchable(text: $query, prompt: "Search exercises")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(addTitle) {
                        onAdd(orderedSelection())
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
            }
            .task(id: query) { await reload() }
        }
    }

    private var addTitle: String {
        selection.isEmpty ? "Add" : "Add (\(selection.count))"
    }

    private func toggle(_ id: Int64) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    /// Preserve the displayed (alphabetical) order when handing ids back.
    private func orderedSelection() -> [Int64] {
        items.map(\.id).filter { selection.contains($0) }
    }

    private func reload() async {
        do {
            items = try db.exercises.search(query)
            loadError = nil
        } catch {
            loadError = (error as NSError).localizedDescription
        }
    }
}
