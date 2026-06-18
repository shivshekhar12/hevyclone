import SwiftUI

extension WorkoutRepository.FinishSummary: Identifiable {
    public var id: Int64 { workoutId }
}

/// Post-finish summary: duration, volume, sets. (New-PR display attaches here
/// once `PRService` is wired, per the architecture doc.)
struct WorkoutFinishedScreen: View {
    let summary: WorkoutRepository.FinishSummary
    let weightUnit: WeightUnit
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.green)
                    .padding(.top, 32)

                Text("Workout Complete")
                    .font(.title.bold())

                HStack(spacing: 16) {
                    stat(value: Format.clock(summary.durationSeconds), label: "Duration")
                    stat(value: volumeString, label: "Volume")
                    stat(value: "\(summary.totalSets)", label: "Sets")
                }

                Text("\(summary.exerciseCount) exercise\(summary.exerciseCount == 1 ? "" : "s")")
                    .foregroundStyle(.secondary)

                Spacer()

                Button(action: onDone) {
                    Text("Done")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)
            }
            .padding()
            .interactiveDismissDisabled()
        }
    }

    private var volumeString: String {
        let value = UnitConvert.weight(fromKg: summary.totalVolume, to: weightUnit)
        return "\(Format.number(value, maxFractionDigits: 0)) \(Format.weightUnitLabel(weightUnit))"
    }

    private func stat(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title3.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}
