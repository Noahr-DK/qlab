import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Shared between the app and the widget extension.
struct WorkoutActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var name: String
        var start: Date
        var exercise: String
        var detail: String
        var restStart: Date?
        var restEnd: Date?
        var setsDone: Int
        var setsTotal: Int
    }
    var workoutId: String
}
#endif
