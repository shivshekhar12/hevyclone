import SwiftUI

/// The live workout-logging screen — the most critical screen in the app.
/// Presented as a full-screen cover while a session is active. All state lives in
/// the `ActiveWorkoutCoordinator`, which persists every change to SQLite, so this
/// view is a pure projection of that state.
struct ActiveWorkoutScreen: View {
    @ObservedObject var coordinator: ActiveWorkoutCoordinator

    @State private var showingPicker = false
    @State private var showingFinishConfirm = false
    @State private var showingDiscardConfirm = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                content
                RestTimerBar(coordinator: coordinator)
                    .padding(.bottom, 8)
                    .animation(.spring(duration: 0.3), value: coordinator.restRemaining == nil)
            }
            .navigationTitle(coordinator.workout?.name ?? "Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .sheet(isPresented: $showingPicker) {
                ExercisePickerSheet { ids in coordinator.addExercises(ids) }
            }
            .confirmationDialog("Finish this workout?", isPresented: $showingFinishConfirm, titleVisibility: .visible) {
                Button("Finish Workout") { coordinator.finish() }
                Button("Keep Going", role: .cancel) {}
            } message: {
                Text("Uncompleted sets will be discarded.")
            }
            .confirmationDialog("Discard this workout?", isPresented: $showingDiscardConfirm, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) { coordinator.discard() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes the in-progress workout.")
            }
            .alert("Something went wrong",
                   isPresented: Binding(
                       get: { coordinator.errorMessage != nil },
                       set: { if !$0 { coordinator.errorMessage = nil } }
                   ),
                   presenting: coordinator.errorMessage) { _ in
                Button("OK", role: .cancel) {}
            } message: { Text($0) }
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if coordinator.exercises.isEmpty {
            emptyState
        } else {
            exerciseList
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Exercises Yet", systemImage: "dumbbell")
        } description: {
            Text("Add an exercise to start logging sets.")
        } actions: {
            Button("Add Exercise") { showingPicker = true }
                .buttonStyle(.borderedProminent)
        }
    }

    private var exerciseList: some View {
        List {
            ForEach(coordinator.exercises) { exercise in
                exerciseSection(exercise)
            }

            Section {
                Button { showingPicker = true } label: {
                    Label("Add Exercise", systemImage: "plus.circle.fill")
                }
                Button(role: .destructive) { showingDiscardConfirm = true } label: {
                    Label("Discard Workout", systemImage: "trash")
                }
            }
        }
        .listStyle(.insetGrouped)
        // Keep the rest bar from covering the bottom controls.
        .safeAreaPadding(.bottom, coordinator.restRemaining == nil ? 0 : 64)
    }

    private func exerciseSection(_ exercise: ActiveExercise) -> some View {
        Section {
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                SetRow(
                    set: set,
                    previous: exercise.previousSet(at: index),
                    fields: exercise.fields,
                    setNumber: exercise.workingSetNumber(upTo: index),
                    weightUnit: coordinator.weightUnit(for: exercise.exercise),
                    distanceUnit: coordinator.distanceUnit,
                    onChange: { coordinator.updateSet($0) },
                    onCycleType: { coordinator.cycleSetType(set) },
                    onToggleComplete: { coordinator.toggleComplete(set, in: exercise) }
                )
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        coordinator.removeSet(set, from: exercise)
                    } label: { Label("Delete", systemImage: "trash") }
                }
            }

            Button { coordinator.addSet(to: exercise) } label: {
                Label("Add Set", systemImage: "plus")
                    .font(.subheadline)
            }
        } header: {
            ExerciseSectionHeader(
                exercise: exercise,
                weightUnit: coordinator.weightUnit(for: exercise.exercise),
                distanceUnit: coordinator.distanceUnit,
                onRemove: { coordinator.removeExercise(exercise) }
            )
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { coordinator.minimize() } label: {
                Image(systemName: "chevron.down")
            }
            .accessibilityLabel("Minimize")
        }
        ToolbarItem(placement: .principal) {
            Label(Format.clock(coordinator.elapsedSeconds), systemImage: "stopwatch")
                .font(.headline.monospacedDigit())
                .labelStyle(.titleAndIcon)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Finish") { showingFinishConfirm = true }
                .fontWeight(.semibold)
                .disabled(coordinator.completedSetCount == 0)
        }
    }
}

/// Section header: exercise name, an overflow menu, and the column labels that
/// line up with the fields in each `SetRow`.
private struct ExerciseSectionHeader: View {
    let exercise: ActiveExercise
    let weightUnit: WeightUnit
    let distanceUnit: DistanceUnit
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(exercise.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
                Spacer()
                Menu {
                    Button(role: .destructive, action: onRemove) {
                        Label("Remove Exercise", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }

            columnLabels
        }
        .padding(.vertical, 4)
    }

    private var columnLabels: some View {
        HStack(spacing: 8) {
            Text("Set").frame(width: 28)
            Text("Previous").frame(width: 78, alignment: .leading)
            ForEach(exercise.fields, id: \.self) { field in
                Text(label(for: field)).frame(maxWidth: .infinity)
            }
            Image(systemName: "checkmark").frame(width: 28)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .textCase(nil)
    }

    private func label(for field: SetField) -> String {
        switch field {
        case .weight:   return "\(exercise.exercise.type.weightColumnTitle) (\(Format.weightUnitLabel(weightUnit)))"
        case .reps:     return "Reps"
        case .duration: return "Time (s)"
        case .distance: return "Dist (\(Format.distanceUnitLabel(distanceUnit)))"
        }
    }
}
