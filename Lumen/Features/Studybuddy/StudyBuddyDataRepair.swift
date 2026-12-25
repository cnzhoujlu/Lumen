import Foundation
import SwiftData

/// Lightweight, idempotent repair for records written before the Studybuddy
/// parity fields existed. It fills missing values and normalizes known legacy
/// enum values without deleting data or rewriting user-authored question text.
enum StudyBuddyDataRepair {
    static func repair(container: ModelContainer) {
        let context = ModelContext(container)
        let questions = (try? context.fetch(FetchDescriptor<StudyQuestion>())) ?? []
        let records = (try? context.fetch(FetchDescriptor<StudyQuizRecord>())) ?? []
        let mistakes = (try? context.fetch(FetchDescriptor<Mistake>())) ?? []

        var questionsByID: [String: StudyQuestion] = [:]
        for question in questions where questionsByID[question.id] == nil {
            questionsByID[question.id] = question
        }
        var recordsByID: [String: StudyQuizRecord] = [:]
        for record in records where recordsByID[record.id] == nil {
            recordsByID[record.id] = record
        }

        for record in records {
            if record.statusRaw.isEmpty { record.statusRaw = "completed" }
            if record.defaultTitle.isEmpty {
                record.defaultTitle = derivedDefaultTitle(
                    record: record,
                    recordsByID: recordsByID,
                    questionsByID: questionsByID
                )
            }
            if record.title.isEmpty {
                record.title = record.defaultTitle
            }
        }

        for question in questions where question.reviewIndexDecimal == nil {
            question.reviewIndexDecimal = question.effectiveReviewIndex
        }

        var questionIDByStemKey: [String: String] = [:]
        questionIDByStemKey.reserveCapacity(questions.count)
        for question in questions {
            let key = StudyQuestionStatistics.stemKey(courseName: question.courseName, stem: question.stem)
            if questionIDByStemKey[key] == nil {
                questionIDByStemKey[key] = question.id
            }
        }

        for mistake in mistakes {
            if mistake.addedByRaw == "from-question-bank" {
                mistake.addedByRaw = "manual"
            }
            if mistake.addedByRaw == "self-test",
               let firstSourceID = mistake.sourceSessionIDs.first,
               let sourceRecord = recordsByID[firstSourceID],
               sourceRecord.kindRaw == "self-test",
               sourceRecord.sessionState?.config.autoAddMistakes == false {
                mistake.addedByRaw = "settlement"
            }
            if mistake.questionID == nil {
                mistake.questionID = questionIDByStemKey[
                    StudyQuestionStatistics.stemKey(courseName: mistake.courseName, stem: mistake.stem)
                ]
            }
            if mistake.reviewCount > 0 || mistake.correctCount > 0 {
                mistake.wrongCount = max(mistake.wrongCount, mistake.reviewCount - mistake.correctCount)
            }
        }

        try? context.save()
    }

    private static func derivedDefaultTitle(
        record: StudyQuizRecord,
        recordsByID: [String: StudyQuizRecord],
        questionsByID: [String: StudyQuestion]
    ) -> String {
        if record.kindRaw == "mistake-review" {
            return StudyQuizTitle.mistakeReviewTitle
        }
        if let parentID = record.parentSessionID ?? record.replayOf,
           let parent = recordsByID[parentID] {
            if record.replayOf != nil {
                return StudyQuizTitle.replayDefault(parentTitle: parent.resolvedTitle)
            }
            if record.retryKindRaw == "wrong" {
                return StudyQuizTitle.retryWrongDefault(parentTitle: parent.resolvedTitle)
            }
        }
        let snapshots = record.sessionState?.questionSnapshots ?? [:]
        let selectedQuestions = record.questionIDs.compactMap { questionsByID[$0] }
        let sources = selectedQuestions.map(\.source) + record.questionIDs.compactMap { snapshots[$0]?.source }
        let courses = selectedQuestions.map(\.courseName) + record.questionIDs.compactMap { snapshots[$0]?.courseName }
        return StudyQuizTitle.selfTestDefault(sources: sources, courses: courses)
    }
}
