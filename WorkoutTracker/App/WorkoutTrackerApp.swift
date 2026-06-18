import SwiftUI

@main
struct WorkoutTrackerApp: App {
    private let database: DatabaseManager
    @StateObject private var coordinator: ActiveWorkoutCoordinator

    init() {
        let db = DatabaseManager.shared
        db.bootstrap()                      // seed the catalog on first launch
        self.database = db
        _coordinator = StateObject(wrappedValue: ActiveWorkoutCoordinator(database: db))
    }

    var body: some Scene {
        WindowGroup {
            RootView(coordinator: coordinator)
                .environment(\.db, database)
        }
    }
}

/// App shell. The full architecture has five tabs; this is the minimal host that
/// makes the active-workout feature reachable and demonstrates the global session
/// overlay + restore-on-launch. The active session lives ABOVE the content as a
/// resume bar / full-screen cover so it survives navigation.
struct RootView: View {
    @ObservedObject var coordinator: ActiveWorkoutCoordinator

    var body: some View {
        WorkoutHomeScreen(coordinator: coordinator)
            .safeAreaInset(edge: .bottom) {
                if coordinator.isActive && !coordinator.isPresented {
                    ResumeBar(coordinator: coordinator)
                }
            }
            .fullScreenCover(isPresented: $coordinator.isPresented) {
                ActiveWorkoutScreen(coordinator: coordinator)
            }
            .sheet(item: Binding(
                get: { coordinator.finishSummary },
                set: { if $0 == nil { coordinator.clearFinishSummary() } }
            )) { summary in
                WorkoutFinishedScreen(
                    summary: summary,
                    weightUnit: coordinator.globalWeightUnit
                ) { coordinator.clearFinishSummary() }
            }
            .task { coordinator.restoreIfNeeded() }
    }
}

/// Minimal Workout-tab root: start / resume an empty session.
struct WorkoutHomeScreen: View {
    @ObservedObject var coordinator: ActiveWorkoutCoordinator

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer()
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                Text("Ready to train?")
                    .font(.title2.bold())

                Button {
                    coordinator.startEmptyWorkout()
                } label: {
                    Label(coordinator.isActive ? "Resume Workout" : "Start Empty Workout",
                          systemImage: coordinator.isActive ? "arrow.uturn.up" : "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)

                Spacer()
            }
            .navigationTitle("Workout")
        }
    }
}

/// Minimized session indicator floating above the tab content.
struct ResumeBar: View {
    @ObservedObject var coordinator: ActiveWorkoutCoordinator

    var body: some View {
        Button { coordinator.resume() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(coordinator.workout?.name ?? "Active Workout")
                        .font(.subheadline.weight(.semibold))
                    Text("\(Format.clock(coordinator.elapsedSeconds)) · \(coordinator.completedSetCount) sets")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.up")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor.opacity(0.4)))
            .padding(.horizontal)
        }
        .buttonStyle(.plain)
    }
}
