import SwiftUI

/// One editable set row: a tappable type/number badge, the previous session's
/// values shown as ghost placeholders, the logged fields for this exercise type,
/// and a completion checkmark. Every edit is pushed up through `onChange` so the
/// coordinator can persist it immediately.
struct SetRow: View {
    let set: WorkoutSet
    let previous: WorkoutSet?
    let fields: [SetField]
    let setNumber: Int
    let weightUnit: WeightUnit
    let distanceUnit: DistanceUnit

    let onChange: (WorkoutSet) -> Void
    let onCycleType: () -> Void
    let onToggleComplete: () -> Void

    @State private var weightText = ""
    @State private var repsText = ""
    @State private var durationText = ""
    @State private var distanceText = ""

    var body: some View {
        HStack(spacing: 8) {
            badge

            previousColumn
                .frame(width: 78, alignment: .leading)

            ForEach(fields, id: \.self) { field in
                fieldEditor(for: field)
            }

            completeButton
        }
        .padding(.vertical, 2)
        .listRowBackground(set.isCompleted ? Color.green.opacity(0.15) : Color(.systemBackground))
        .onAppear(perform: syncFromModel)
        .onChange(of: set) { _, _ in syncFromModel() }
    }

    // MARK: Badge (set number / type)

    private var badge: some View {
        Button(action: onCycleType) {
            Text(badgeText)
                .font(.subheadline.weight(.semibold))
                .frame(width: 28, height: 28)
                .background(badgeColor.opacity(0.18))
                .foregroundStyle(badgeColor)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private var badgeText: String {
        switch set.setType {
        case .normal: return "\(setNumber)"
        case .warmup: return "W"
        case .failure: return "F"
        case .drop: return "D"
        }
    }

    private var badgeColor: Color {
        switch set.setType {
        case .normal: return .secondary
        case .warmup: return .orange
        case .failure: return .red
        case .drop: return .purple
        }
    }

    // MARK: Previous column

    private var previousColumn: some View {
        Text(previousSummary ?? "—")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var previousSummary: String? {
        guard let previous else { return nil }
        var parts: [String] = []
        for field in fields {
            switch field {
            case .weight:
                if let kg = previous.weight {
                    parts.append(Format.number(UnitConvert.weight(fromKg: kg, to: weightUnit)))
                }
            case .reps:
                if let reps = previous.reps { parts.append("\(reps)") }
            case .duration:
                if let secs = previous.duration { parts.append(Format.clock(secs)) }
            case .distance:
                if let m = previous.distance {
                    parts.append(Format.number(UnitConvert.distance(fromMeters: m, to: distanceUnit)))
                }
            }
        }
        guard !parts.isEmpty else { return nil }
        // weight × reps reads naturally; everything else space-joined.
        if fields == [.weight, .reps] { return parts.joined(separator: " × ") }
        return parts.joined(separator: " ")
    }

    // MARK: Field editors

    @ViewBuilder
    private func fieldEditor(for field: SetField) -> some View {
        switch field {
        case .weight:
            numericField(text: $weightText, placeholder: placeholder(for: .weight), decimal: true)
        case .reps:
            numericField(text: $repsText, placeholder: placeholder(for: .reps), decimal: false)
        case .duration:
            numericField(text: $durationText, placeholder: placeholder(for: .duration), decimal: false)
        case .distance:
            numericField(text: $distanceText, placeholder: placeholder(for: .distance), decimal: true)
        }
    }

    private func numericField(text: Binding<String>, placeholder: String, decimal: Bool) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .onChange(of: text.wrappedValue) { _, _ in commit() }
    }

    /// Ghost text = the previous session's value for that field, so an empty
    /// field hints what you did last time.
    private func placeholder(for field: SetField) -> String {
        guard let previous else { return "—" }
        switch field {
        case .weight:
            if let kg = previous.weight {
                return Format.number(UnitConvert.weight(fromKg: kg, to: weightUnit))
            }
        case .reps:
            if let reps = previous.reps { return "\(reps)" }
        case .duration:
            if let secs = previous.duration { return "\(secs)" }
        case .distance:
            if let m = previous.distance {
                return Format.number(UnitConvert.distance(fromMeters: m, to: distanceUnit))
            }
        }
        return "—"
    }

    // MARK: Complete button

    private var completeButton: some View {
        Button(action: onToggleComplete) {
            Image(systemName: set.isCompleted ? "checkmark.square.fill" : "square")
                .font(.title2)
                .foregroundStyle(set.isCompleted ? .green : .secondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: Model <-> text sync

    private func syncFromModel() {
        let newWeight = set.weight.map { Format.number(UnitConvert.weight(fromKg: $0, to: weightUnit)) } ?? ""
        if newWeight != weightText { weightText = newWeight }

        let newReps = set.reps.map(String.init) ?? ""
        if newReps != repsText { repsText = newReps }

        let newDuration = set.duration.map(String.init) ?? ""
        if newDuration != durationText { durationText = newDuration }

        let newDistance = set.distance.map { Format.number(UnitConvert.distance(fromMeters: $0, to: distanceUnit)) } ?? ""
        if newDistance != distanceText { distanceText = newDistance }
    }

    /// Parse the text fields back into canonical units and emit the updated set.
    private func commit() {
        var updated = set

        if fields.contains(.weight) {
            updated.weight = parseDouble(weightText).map { UnitConvert.weightToKg($0, from: weightUnit) }
        }
        if fields.contains(.reps) {
            updated.reps = parseInt(repsText)
        }
        if fields.contains(.duration) {
            updated.duration = parseInt(durationText)
        }
        if fields.contains(.distance) {
            updated.distance = parseDouble(distanceText).map { UnitConvert.distanceToMeters($0, from: distanceUnit) }
        }

        // Only notify if something actually changed, to avoid write churn.
        if updated != set { onChange(updated) }
    }

    private func parseDouble(_ s: String) -> Double? {
        let trimmed = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return trimmed.isEmpty ? nil : Double(trimmed)
    }

    private func parseInt(_ s: String) -> Int? {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : Int(trimmed)
    }
}
