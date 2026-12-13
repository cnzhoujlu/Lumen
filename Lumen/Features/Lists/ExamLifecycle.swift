import Foundation
import SwiftData

enum ExamLifecycle {
    /// Exams whose end time has passed are complete even if the user never
    /// manually toggled them.
    @MainActor
    static func markOverdueDone(exams: [Exam], context: ModelContext) {
        let now = Date()
        var changed = false
        for exam in exams where !exam.done && exam.endDateTime < now {
            exam.done = true
            exam.updatedAt = now
            changed = true
        }
        if changed { try? context.save() }
    }
}
