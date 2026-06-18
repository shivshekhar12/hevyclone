import Foundation
import GRDB

/// Read access to the exercise catalog. The active workout only needs listing +
/// search (for the "add exercise" picker); the full CRUD surface from the
/// architecture doc lives with the Exercises tab and is out of scope here.
struct ExerciseRepository {
    let dbWriter: any DatabaseWriter

    /// A catalog row flattened for list display: exercise + joined primary muscle
    /// and equipment names.
    struct ListItem: Identifiable, Hashable, FetchableRecord, Decodable {
        var id: Int64
        var name: String
        var type: ExerciseType
        var muscleName: String?
        var equipmentName: String?

        /// "Bench Press · Barbell" style subtitle.
        var subtitle: String {
            [muscleName, equipmentName].compactMap { $0 }.joined(separator: " · ")
        }
    }

    private static let listSQL = """
        SELECT e.id, e.name, e.type,
               m.name  AS muscleName,
               eq.name AS equipmentName
        FROM exercise e
        LEFT JOIN muscleGroup m  ON m.id  = e.primaryMuscleGroupId
        LEFT JOIN equipment   eq ON eq.id = e.equipmentId
        """

    /// All exercises, alphabetical.
    func allExercises() throws -> [ListItem] {
        try dbWriter.read { db in
            try ListItem.fetchAll(db, sql: Self.listSQL + "\nORDER BY e.name COLLATE NOCASE")
        }
    }

    /// Name-substring search; empty query returns everything.
    func search(_ query: String) throws -> [ListItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return try allExercises() }
        return try dbWriter.read { db in
            try ListItem.fetchAll(
                db,
                sql: Self.listSQL + "\nWHERE e.name LIKE ? ESCAPE '\\' ORDER BY e.name COLLATE NOCASE",
                arguments: ["%\(escapeLike(trimmed))%"]
            )
        }
    }

    private func escapeLike(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
         .replacingOccurrences(of: "%", with: "\\%")
         .replacingOccurrences(of: "_", with: "\\_")
    }
}
