import Foundation
import GRDB

/// Seeds the bundled reference catalog (muscle groups, equipment, a starter set
/// of common exercises) on first launch. This is real reference data the app
/// ships with — not mock workout data — so the exercise picker is populated the
/// first time a user opens the app.
struct SeedService {
    let dbWriter: any DatabaseWriter

    /// Inserts the catalog in one transaction, but only if no exercises exist yet.
    func seedIfNeeded() throws {
        try dbWriter.write { db in
            let alreadySeeded = try Exercise.fetchCount(db) > 0
            guard !alreadySeeded else { return }

            let now = Date()

            // Muscle groups (name -> rowid).
            var muscleId: [String: Int64] = [:]
            for (name, region) in Self.muscleGroups {
                var mg = MuscleGroup(id: nil, name: name, bodyRegion: region)
                try mg.insert(db)
                muscleId[name] = mg.id
            }

            // Equipment (name -> rowid).
            var equipId: [String: Int64] = [:]
            for name in Self.equipment {
                var eq = Equipment(id: nil, name: name)
                try eq.insert(db)
                equipId[name] = eq.id
            }

            // Exercises.
            for seed in Self.exercises {
                var exercise = Exercise(
                    id: nil,
                    name: seed.name,
                    type: seed.type,
                    primaryMuscleGroupId: muscleId[seed.muscle],
                    equipmentId: seed.equipment.flatMap { equipId[$0] },
                    isCustom: false,
                    imagePath: nil,
                    instructions: nil,
                    defaultRestSeconds: nil,
                    unitOverride: nil,
                    createdAt: now,
                    updatedAt: now
                )
                try exercise.insert(db)
            }
        }
    }

    // MARK: - Bundled data

    private static let muscleGroups: [(String, String?)] = [
        ("Chest", "Chest"),
        ("Upper Back", "Back"),
        ("Lats", "Back"),
        ("Shoulders", "Shoulders"),
        ("Biceps", "Arms"),
        ("Triceps", "Arms"),
        ("Forearms", "Arms"),
        ("Quadriceps", "Legs"),
        ("Hamstrings", "Legs"),
        ("Glutes", "Legs"),
        ("Calves", "Legs"),
        ("Abdominals", "Core")
    ]

    private static let equipment: [String] = [
        "Barbell", "Dumbbell", "Machine", "Cable", "Bodyweight", "Kettlebell"
    ]

    private struct ExerciseSeed {
        let name: String
        let type: ExerciseType
        let muscle: String
        let equipment: String?
    }

    private static let exercises: [ExerciseSeed] = [
        // Chest
        .init(name: "Bench Press", type: .weightReps, muscle: "Chest", equipment: "Barbell"),
        .init(name: "Incline Bench Press", type: .weightReps, muscle: "Chest", equipment: "Barbell"),
        .init(name: "Dumbbell Bench Press", type: .weightReps, muscle: "Chest", equipment: "Dumbbell"),
        .init(name: "Chest Fly", type: .weightReps, muscle: "Chest", equipment: "Cable"),
        .init(name: "Push Up", type: .bodyweightReps, muscle: "Chest", equipment: "Bodyweight"),
        // Back
        .init(name: "Deadlift", type: .weightReps, muscle: "Upper Back", equipment: "Barbell"),
        .init(name: "Barbell Row", type: .weightReps, muscle: "Upper Back", equipment: "Barbell"),
        .init(name: "Lat Pulldown", type: .weightReps, muscle: "Lats", equipment: "Cable"),
        .init(name: "Seated Cable Row", type: .weightReps, muscle: "Upper Back", equipment: "Cable"),
        .init(name: "Pull Up", type: .weightedBodyweight, muscle: "Lats", equipment: "Bodyweight"),
        // Shoulders
        .init(name: "Overhead Press", type: .weightReps, muscle: "Shoulders", equipment: "Barbell"),
        .init(name: "Dumbbell Shoulder Press", type: .weightReps, muscle: "Shoulders", equipment: "Dumbbell"),
        .init(name: "Lateral Raise", type: .weightReps, muscle: "Shoulders", equipment: "Dumbbell"),
        // Arms
        .init(name: "Barbell Curl", type: .weightReps, muscle: "Biceps", equipment: "Barbell"),
        .init(name: "Dumbbell Curl", type: .weightReps, muscle: "Biceps", equipment: "Dumbbell"),
        .init(name: "Triceps Pushdown", type: .weightReps, muscle: "Triceps", equipment: "Cable"),
        .init(name: "Dip", type: .weightedBodyweight, muscle: "Triceps", equipment: "Bodyweight"),
        // Legs
        .init(name: "Back Squat", type: .weightReps, muscle: "Quadriceps", equipment: "Barbell"),
        .init(name: "Leg Press", type: .weightReps, muscle: "Quadriceps", equipment: "Machine"),
        .init(name: "Romanian Deadlift", type: .weightReps, muscle: "Hamstrings", equipment: "Barbell"),
        .init(name: "Leg Curl", type: .weightReps, muscle: "Hamstrings", equipment: "Machine"),
        .init(name: "Hip Thrust", type: .weightReps, muscle: "Glutes", equipment: "Barbell"),
        .init(name: "Standing Calf Raise", type: .weightReps, muscle: "Calves", equipment: "Machine"),
        // Core / conditioning
        .init(name: "Plank", type: .duration, muscle: "Abdominals", equipment: "Bodyweight"),
        .init(name: "Hanging Leg Raise", type: .bodyweightReps, muscle: "Abdominals", equipment: "Bodyweight"),
        .init(name: "Running", type: .distanceDuration, muscle: "Quadriceps", equipment: nil)
    ]
}
