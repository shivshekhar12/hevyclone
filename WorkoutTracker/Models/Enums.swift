import Foundation
import GRDB

// MARK: - Storage conventions
//
// All physical quantities are stored in CANONICAL units so analytics/aggregation
// is unit-free and display conversion happens only in the view layer:
//   - weight   -> kilograms (Double)
//   - distance -> meters     (Double)
//   - duration -> seconds    (Int)
// `WeightUnit` / `DistanceUnit` are *display* preferences (global + per-exercise
// override), never used to store data.

/// What a given exercise actually measures — drives which fields are logged.
enum ExerciseType: String, Codable, CaseIterable, DatabaseValueConvertible {
    case weightReps          // barbell/dumbbell: weight + reps
    case bodyweightReps      // pull-ups, push-ups: reps only
    case weightedBodyweight  // weighted dips/pull-ups: added weight + reps
    case assistedBodyweight  // assisted machine: (negative/assist) weight + reps
    case repsOnly            // generic reps with no load
    case duration            // planks, stretches: time only
    case distanceDuration    // cardio: distance + time
}

/// Per-set marker, cycled by tapping the set-type letter.
enum SetType: String, Codable, CaseIterable, DatabaseValueConvertible {
    case warmup
    case normal
    case failure
    case drop
}

enum WeightUnit: String, Codable, CaseIterable, DatabaseValueConvertible {
    case kg
    case lbs
}

enum DistanceUnit: String, Codable, CaseIterable, DatabaseValueConvertible {
    case km
    case mi
}

enum AppTheme: String, Codable, CaseIterable, DatabaseValueConvertible {
    case system
    case light
    case dark
}

/// Estimated-1RM formula used for the 1RM trend chart and 1RM PRs.
enum OneRepMaxFormula: String, Codable, CaseIterable, DatabaseValueConvertible {
    case epley    // w * (1 + reps/30)
    case brzycki  // w * 36 / (37 - reps)
}

/// Categories of personal record tracked per exercise.
enum PRType: String, Codable, CaseIterable, DatabaseValueConvertible {
    case heaviestWeight   // max weight for any single set
    case oneRepMax        // best estimated 1RM
    case bestSetVolume    // max (weight * reps) in a single set
    case mostReps         // most reps at a given weight (see PR.referenceWeight)
    case bestDuration     // longest duration (duration exercises)
    case bestDistance     // farthest distance (cardio)
}
