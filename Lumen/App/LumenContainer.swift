import SwiftData
import Foundation

enum LumenSchema {
    static let models: [any PersistentModel.Type] = [
        Semester.self,
        Vacation.self,
        VacationPlan.self,
        PeriodSlot.self,
        Course.self,
        CourseSlot.self,
        ScheduleItem.self,
        Assignment.self,
        Exam.self,
        GradeRecord.self,
        Notice.self,
        StudyResource.self,
        ResourceNote.self,
        Mistake.self,
        GPARecord.self,
        LedgerEntry.self,
        LedgerBudget.self,
        FocusSessionRecord.self,
        CineEntry.self,
        MagicCard.self,
        VocabDeck.self,
        VocabWord.self,
        VocabSessionRecord.self,
        StudyQuestion.self,
        StudyQuestionFolder.self,
        StudyQuizRecord.self,
        CalorieEntry.self,
        CalorieFavorite.self,
        CalorieGoalSettings.self,
        Trip.self,
        TripEvent.self,
        AppPreferences.self
    ]

    static var container: ModelContainer {
        let schema = Schema(models)
        let configuration = ModelConfiguration("Lumen", schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // A schema change during development should not brick the app: fall
            // back to an in-memory store so the UI still runs and can explain.
            let fallback = ModelConfiguration("LumenFallback", schema: schema, isStoredInMemoryOnly: true)
            return try! ModelContainer(for: schema, configurations: [fallback])
        }
    }

    static var previewContainer: ModelContainer {
        let schema = Schema(models)
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try! ModelContainer(for: schema, configurations: [configuration])
    }
}

// MARK: - Seeding

enum LumenSeeder {
    /// The Android build always has a 12-period table; reproducing it here means
    /// a new install can add a course without visiting the period editor first.
    static let defaultPeriods: [(Int, Int)] = [
        (8 * 60, 8 * 60 + 45),
        (8 * 60 + 55, 9 * 60 + 40),
        (10 * 60, 10 * 60 + 45),
        (10 * 60 + 55, 11 * 60 + 40),
        (14 * 60, 14 * 60 + 45),
        (14 * 60 + 55, 15 * 60 + 40),
        (16 * 60, 16 * 60 + 45),
        (16 * 60 + 55, 17 * 60 + 40),
        (19 * 60, 19 * 60 + 45),
        (19 * 60 + 55, 20 * 60 + 40),
        (20 * 60 + 50, 21 * 60 + 35),
        (21 * 60 + 45, 22 * 60 + 30)
    ]

    @MainActor
    static func seedIfNeeded(_ context: ModelContext) {
        let prefsCount = (try? context.fetchCount(FetchDescriptor<AppPreferences>())) ?? 0
        if prefsCount == 0 {
            context.insert(AppPreferences())
        }

        let periodCount = (try? context.fetchCount(FetchDescriptor<PeriodSlot>())) ?? 0
        if periodCount == 0 {
            for (offset, pair) in defaultPeriods.enumerated() {
                context.insert(PeriodSlot(index: offset + 1, startMinute: pair.0, endMinute: pair.1))
            }
        }

        try? context.save()
    }

    @MainActor
    static func clearStudyData(_ context: ModelContext) throws {
        try context.delete(model: Course.self)
        try context.delete(model: CourseSlot.self)
        try context.delete(model: VacationPlan.self)
        try context.delete(model: ScheduleItem.self)
        try context.delete(model: Assignment.self)
        try context.delete(model: Exam.self)
        try context.delete(model: Notice.self)
        try context.delete(model: StudyResource.self)
        try context.delete(model: ResourceNote.self)
        try context.delete(model: Mistake.self)
        try context.delete(model: GPARecord.self)
        try context.delete(model: LedgerEntry.self)
        try context.delete(model: LedgerBudget.self)
        try context.delete(model: FocusSessionRecord.self)
        try context.delete(model: Semester.self)
        try context.save()
    }
}
