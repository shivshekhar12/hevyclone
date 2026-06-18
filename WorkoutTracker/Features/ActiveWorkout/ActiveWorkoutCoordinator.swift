import Foundation
import Combine

/// The single source of truth for the in-progress workout session. Lives for the
/// app's lifetime (`@StateObject` at the root) so it survives tab switches; and
/// because **every mutation is written straight to SQLite**, it also survives an
/// app kill — `restoreIfNeeded()` rebuilds it from disk on the next launch.
///
/// Views call command methods here; they never touch the repository or GRDB.
@MainActor
final class ActiveWorkoutCoordinator: ObservableObject {

    // MARK: Published state

    @Published private(set) var workout: Workout?
    @Published private(set) var exercises: [ActiveExercise] = []

    /// Whether the full-screen logging UI is showing. A session can be active
    /// while this is false (minimized to the resume bar).
    @Published var isPresented = false

    /// Driven by the 1 Hz timer; everything time-based derives from it.
    @Published private(set) var now = Date()
    @Published private(set) var rest: RestTimerState?

    /// Surfaced to the UI as an alert when a DB write fails.
    @Published var errorMessage: String?

    /// Set when a workout finishes, consumed by the finished screen.
    @Published private(set) var finishSummary: WorkoutRepository.FinishSummary?

    // MARK: Dependencies

    private let workoutsRepo: WorkoutRepository
    private let settingsRepo: SettingsRepository
    private var settings: AppSettings = AppSettings()
    private var ticker: Timer?

    init(database: DatabaseManager) {
        self.workoutsRepo = database.workouts
        self.settingsRepo = database.settings
        self.settings = (try? settingsRepo.fetchSettings()) ?? AppSettings()
    }

    // MARK: Derived values

    var isActive: Bool { workout != nil }

    var elapsedSeconds: Int {
        guard let workout else { return 0 }
        return max(0, Int(now.timeIntervalSince(workout.startedAt)))
    }

    /// Whole seconds left on the rest countdown, or nil when no rest is running.
    var restRemaining: Int? {
        guard let rest else { return nil }
        return max(0, Int(rest.endsAt.timeIntervalSince(now).rounded(.up)))
    }

    /// Completed-set count across the session — for the resume bar / header.
    var completedSetCount: Int {
        exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count }
    }

    /// The global display weight unit (used for whole-session summaries).
    var globalWeightUnit: WeightUnit { settings.weightUnit }

    /// Display weight unit for an exercise (per-exercise override beats global).
    func weightUnit(for exercise: Exercise) -> WeightUnit {
        exercise.unitOverride ?? settings.weightUnit
    }

    var distanceUnit: DistanceUnit { settings.distanceUnit }

    // MARK: - Session lifecycle

    /// Restore an in-progress session from disk on cold launch, if one exists.
    /// Does not present the UI — the resume bar does that.
    func restoreIfNeeded() {
        guard workout == nil else { return }
        do {
            guard let inProgress = try workoutsRepo.fetchInProgressWorkout() else { return }
            workout = inProgress
            exercises = try loadExercises(workoutId: inProgress.id)
            startTicker()
        } catch {
            report(error)
        }
    }

    /// Begin a brand-new empty session and present it.
    func startEmptyWorkout() {
        guard !isActive else { isPresented = true; return }
        do {
            workout = try workoutsRepo.startEmptyWorkout()
            exercises = []
            finishSummary = nil
            startTicker()
            isPresented = true
        } catch {
            report(error)
        }
    }

    func minimize() { isPresented = false }
    func resume() { isPresented = true }

    // MARK: - Exercises

    func addExercises(_ exerciseIds: [Int64]) {
        guard let workoutId = workout?.id else { return }
        do {
            for exerciseId in exerciseIds {
                let loaded = try workoutsRepo.addExercise(workoutId: workoutId, exerciseId: exerciseId)
                let previous = try workoutsRepo.previousSets(
                    exerciseId: exerciseId, excludingWorkoutId: workoutId
                )
                exercises.append(
                    ActiveExercise(
                        workoutExercise: loaded.workoutExercise,
                        exercise: loaded.exercise,
                        sets: loaded.sets,
                        previousSets: previous
                    )
                )
            }
        } catch {
            report(error)
        }
    }

    func removeExercise(_ exercise: ActiveExercise) {
        guard let workoutId = workout?.id, let weId = exercise.workoutExercise.id else { return }
        do {
            try workoutsRepo.removeWorkoutExercise(id: weId, workoutId: workoutId)
            exercises.removeAll { $0.id == exercise.id }
        } catch {
            report(error)
        }
    }

    // MARK: - Sets

    func addSet(to exercise: ActiveExercise) {
        guard let weId = exercise.workoutExercise.id else { return }
        do {
            // New sets inherit the type of the last set (so warmups stay warmups).
            let setType = exercise.sets.last?.setType ?? .normal
            let newSet = try workoutsRepo.addSet(
                workoutExerciseId: weId,
                exerciseId: exercise.exercise.id ?? exercise.workoutExercise.exerciseId,
                setType: setType == .warmup ? .normal : setType
            )
            mutate(exerciseId: exercise.id) { $0.sets.append(newSet) }
        } catch {
            report(error)
        }
    }

    func removeSet(_ set: WorkoutSet, from exercise: ActiveExercise) {
        guard let setId = set.id, let weId = exercise.workoutExercise.id else { return }
        do {
            try workoutsRepo.removeSet(id: setId, workoutExerciseId: weId)
            mutate(exerciseId: exercise.id) { ex in
                ex.sets.removeAll { $0.id == set.id }
                for i in ex.sets.indices { ex.sets[i].position = i }
            }
        } catch {
            report(error)
        }
    }

    /// Persist an edited set (called on each field change). Updates in-memory
    /// state then writes through so the disk always matches the UI.
    func updateSet(_ set: WorkoutSet) {
        replaceInMemory(set)
        do { try workoutsRepo.updateSet(set) } catch { report(error) }
    }

    /// Toggle a set's completion. Completing it autofills empty fields from the
    /// previous session and starts the rest timer.
    func toggleComplete(_ set: WorkoutSet, in exercise: ActiveExercise) {
        guard let index = exercise.sets.firstIndex(where: { $0.id == set.id }) else { return }
        var updated = set
        updated.isCompleted.toggle()

        if updated.isCompleted {
            updated.completedAt = Date()
            autofillIfEmpty(&updated, from: exercise.previousSet(at: index), fields: exercise.fields)
            startRest(for: exercise)
        } else {
            updated.completedAt = nil
        }

        replaceInMemory(updated)
        do { try workoutsRepo.updateSet(updated) } catch { report(error) }
    }

    /// Cycle a set's type (normal → warmup → failure → drop → normal).
    func cycleSetType(_ set: WorkoutSet) {
        var updated = set
        updated.setType = set.setType.next
        updateSet(updated)
    }

    private func autofillIfEmpty(_ set: inout WorkoutSet, from previous: WorkoutSet?, fields: [SetField]) {
        guard let previous else { return }
        for field in fields {
            switch field {
            case .weight:   if set.weight == nil   { set.weight = previous.weight }
            case .reps:     if set.reps == nil     { set.reps = previous.reps }
            case .duration: if set.duration == nil { set.duration = previous.duration }
            case .distance: if set.distance == nil { set.distance = previous.distance }
            }
        }
    }

    // MARK: - Finish / discard

    /// Finish the workout, tear down the live state, and surface a summary.
    @discardableResult
    func finish() -> WorkoutRepository.FinishSummary? {
        guard let workoutId = workout?.id else { return nil }
        do {
            let summary = try workoutsRepo.finishWorkout(id: workoutId)
            finishSummary = summary
            teardown()
            return summary
        } catch {
            report(error)
            return nil
        }
    }

    /// Discard the in-progress workout entirely.
    func discard() {
        guard let workoutId = workout?.id else { return }
        do {
            try workoutsRepo.discardWorkout(id: workoutId)
            finishSummary = nil
            teardown()
        } catch {
            report(error)
        }
    }

    private func teardown() {
        stopTicker()
        rest = nil
        exercises = []
        workout = nil
        isPresented = false
    }

    func clearFinishSummary() { finishSummary = nil }

    // MARK: - Rest timer

    func startRest(for exercise: ActiveExercise) {
        let seconds = exercise.workoutExercise.restSeconds
            ?? exercise.exercise.defaultRestSeconds
            ?? settings.defaultRestSeconds
        guard seconds > 0 else { return }
        rest = RestTimerState(
            endsAt: Date().addingTimeInterval(TimeInterval(seconds)),
            total: seconds,
            exerciseName: exercise.name
        )
    }

    func adjustRest(by delta: Int) {
        guard let current = rest else { return }
        let newEnd = current.endsAt.addingTimeInterval(TimeInterval(delta))
        // Don't let an adjustment push the timer into the past.
        rest = RestTimerState(
            endsAt: max(newEnd, now),
            total: max(current.total + delta, 1),
            exerciseName: current.exerciseName
        )
    }

    func skipRest() { rest = nil }

    // MARK: - Timer plumbing

    private func startTicker() {
        guard ticker == nil else { return }
        now = Date()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick() {
        now = Date()
        if let rest, rest.endsAt <= now {
            self.rest = nil
        }
    }

    // MARK: - In-memory helpers

    /// Mutate a single exercise in place.
    private func mutate(exerciseId: Int64, _ body: (inout ActiveExercise) -> Void) {
        guard let idx = exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        body(&exercises[idx])
    }

    /// Replace a set in whichever exercise owns it.
    private func replaceInMemory(_ set: WorkoutSet) {
        for exIdx in exercises.indices {
            if let setIdx = exercises[exIdx].sets.firstIndex(where: { $0.id == set.id }) {
                exercises[exIdx].sets[setIdx] = set
                return
            }
        }
    }

    private func loadExercises(workoutId: Int64?) throws -> [ActiveExercise] {
        guard let workoutId else { return [] }
        let graph = try workoutsRepo.loadGraph(workoutId: workoutId)
        return try graph.map { loaded in
            let previous = try workoutsRepo.previousSets(
                exerciseId: loaded.workoutExercise.exerciseId,
                excludingWorkoutId: workoutId
            )
            return ActiveExercise(
                workoutExercise: loaded.workoutExercise,
                exercise: loaded.exercise,
                sets: loaded.sets,
                previousSets: previous
            )
        }
    }

    private func report(_ error: Error) {
        errorMessage = (error as NSError).localizedDescription
    }
}
