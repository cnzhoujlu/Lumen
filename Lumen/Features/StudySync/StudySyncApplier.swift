import Foundation
import SwiftData

/// Applies the authoritative v2 desktop snapshot and tombstones to local
/// SwiftData models without clearing fields the protocol does not carry.
@MainActor
enum StudySyncApplier {
    private static let allowedTables: Set<String> = ["semesters", "courses", "exams", "assignments"]

    // MARK: Apply

    static func apply(
        snapshot: StudySyncSnapshotDTO,
        tombstones: [StudySyncTombstoneDTO],
        context: ModelContext
    ) throws {
        let now = Date()

        let semesters = fetchAll(Semester.self, context: context)
        var semesterByID = index(semesters, id: { $0.id })
        let courses = fetchAll(Course.self, context: context)
        var courseByID = index(courses, id: { $0.id })
        let exams = fetchAll(Exam.self, context: context)
        var examByID = index(exams, id: { $0.id })
        let assignments = fetchAll(Assignment.self, context: context)
        var assignmentByID = index(assignments, id: { $0.id })

        applySemesters(snapshot.semesters, to: &semesterByID, context: context, now: now)
        applyCourses(snapshot.courses, to: &courseByID, context: context, now: now)
        applyExams(
            snapshot.exams,
            to: &examByID,
            courses: courseByID,
            context: context,
            now: now
        )
        applyAssignments(
            snapshot.assignments,
            to: &assignmentByID,
            courses: courseByID,
            context: context,
            now: now
        )

        applyTombstones(
            tombstones,
            semesterByID: &semesterByID,
            courseByID: &courseByID,
            examByID: &examByID,
            assignmentByID: &assignmentByID,
            context: context,
            now: now
        )

        applyStudybuddyExtensions(snapshot: snapshot, context: context, now: now)
        normalizeCurrentSemester(Array(semesterByID.values))
        try context.save()
    }

    private static func applySemesters(
        _ items: [StudySyncSemesterDTO],
        to byID: inout [String: Semester],
        context: ModelContext,
        now: Date
    ) {
        for dto in items {
            guard let startDate = StudySyncDates.parseLocalDate(dto.startDate) else { continue }
            let name = dto.name.isEmpty ? "未命名学期" : dto.name
            let totalWeeks = min(max(dto.totalWeeks, 1), 30)
            let createdAt = StudySyncDates.parseISO8601(dto.createdAt)
            let updatedAt = StudySyncDates.parseISO8601(dto.updatedAt)

            if let existing = byID[dto.id] {
                existing.name = name
                existing.startDate = startDate
                existing.totalWeeks = totalWeeks
                existing.isCurrent = dto.isCurrent
                if let createdAt { existing.createdAt = createdAt }
                if let updatedAt { existing.updatedAt = updatedAt }
            } else {
                let created = createdAt ?? now
                let semester = Semester(
                    id: dto.id,
                    name: name,
                    startDate: startDate,
                    totalWeeks: totalWeeks,
                    isCurrent: dto.isCurrent,
                    createdAt: created,
                    updatedAt: updatedAt ?? created
                )
                context.insert(semester)
                byID[dto.id] = semester
            }
        }
    }

    private static func applyCourses(
        _ items: [StudySyncCourseDTO],
        to byID: inout [String: Course],
        context: ModelContext,
        now: Date
    ) {
        for dto in items {
            guard !dto.name.isEmpty else { continue }
            let createdAt = StudySyncDates.parseISO8601(dto.createdAt)
            let updatedAt = StudySyncDates.parseISO8601(dto.updatedAt)

            if let existing = byID[dto.id] {
                existing.name = dto.name
                existing.teacher = dto.teacher
                if !dto.colorKey.isEmpty { existing.colorKey = dto.colorKey }
                existing.colorHex = dto.colorHex
                if !dto.source.isEmpty { existing.sourceRaw = dto.source }
                if let createdAt { existing.createdAt = createdAt }
                if let updatedAt { existing.updatedAt = updatedAt }
            } else {
                let created = createdAt ?? now
                let course = Course(
                    id: dto.id,
                    name: dto.name,
                    teacher: dto.teacher,
                    colorKey: dto.colorKey.isEmpty ? "blue" : dto.colorKey,
                    colorHex: dto.colorHex,
                    source: EntrySource(rawValue: dto.source) ?? .manual,
                    createdAt: created,
                    updatedAt: updatedAt ?? created
                )
                context.insert(course)
                byID[dto.id] = course
            }
        }
    }

    private static func applyExams(
        _ items: [StudySyncExamDTO],
        to byID: inout [String: Exam],
        courses: [String: Course],
        context: ModelContext,
        now: Date
    ) {
        for dto in items {
            guard !dto.title.isEmpty, let date = StudySyncDates.parseLocalDate(dto.date) else { continue }
            let course = dto.courseId.flatMap { courses[$0] }
            let deliveryMode = ExamDeliveryMode(rawValue: dto.deliveryMode) ?? .offline
            let scoreType = ExamScoreType(rawValue: dto.scoreType) ?? .raw
            let createdAt = StudySyncDates.parseISO8601(dto.createdAt)
            let updatedAt = StudySyncDates.parseISO8601(dto.updatedAt)

            if let existing = byID[dto.id] {
                existing.title = dto.title
                existing.courseName = dto.courseName
                existing.date = date
                existing.startMinute = dto.startMinute
                existing.endMinute = dto.endMinute
                existing.location = dto.location
                existing.notes = dto.notes
                existing.done = dto.done
                existing.openBook = dto.openBook
                existing.deliveryModeRaw = deliveryMode.rawValue
                existing.scoreTypeRaw = scoreType.rawValue
                existing.scoreNote = dto.scoreNote
                existing.showOnHome = dto.showOnHome
                existing.course = course
                if let createdAt { existing.createdAt = createdAt }
                if let updatedAt { existing.updatedAt = updatedAt }
            } else {
                let created = createdAt ?? now
                let exam = Exam(
                    id: dto.id,
                    title: dto.title,
                    courseName: dto.courseName,
                    date: date,
                    startMinute: dto.startMinute,
                    endMinute: dto.endMinute,
                    location: dto.location,
                    notes: dto.notes,
                    source: .manual,
                    externalKey: nil,
                    done: dto.done,
                    reminderOffsets: nil,
                    openBook: dto.openBook,
                    deliveryMode: deliveryMode,
                    scoreType: scoreType,
                    scoreNote: dto.scoreNote,
                    showOnHome: dto.showOnHome,
                    colorHex: "",
                    createdAt: created,
                    updatedAt: updatedAt ?? created,
                    course: course
                )
                context.insert(exam)
                byID[dto.id] = exam
            }
        }
    }

    private static func applyAssignments(
        _ items: [StudySyncAssignmentDTO],
        to byID: inout [String: Assignment],
        courses: [String: Course],
        context: ModelContext,
        now: Date
    ) {
        for dto in items {
            guard !dto.title.isEmpty, let dueDate = StudySyncDates.parseLocalDate(dto.dueDate) else { continue }
            let course = dto.courseId.flatMap { courses[$0] }
            let createdAt = StudySyncDates.parseISO8601(dto.createdAt)
            let updatedAt = StudySyncDates.parseISO8601(dto.updatedAt)

            if let existing = byID[dto.id] {
                existing.title = dto.title
                existing.courseName = dto.courseName
                existing.dueDate = dueDate
                existing.dueMinute = dto.dueMinute
                existing.dueSecond = dto.dueSecond
                existing.notes = dto.notes
                existing.done = dto.done
                existing.showOnHome = dto.showOnHome
                existing.course = course
                if let createdAt { existing.createdAt = createdAt }
                if let updatedAt { existing.updatedAt = updatedAt }
            } else {
                let created = createdAt ?? now
                let assignment = Assignment(
                    id: dto.id,
                    title: dto.title,
                    courseName: dto.courseName,
                    dueDate: dueDate,
                    dueMinute: dto.dueMinute,
                    dueSecond: dto.dueSecond,
                    notes: dto.notes,
                    source: .manual,
                    externalKey: nil,
                    done: dto.done,
                    reminderOffsets: nil,
                    sourcePlatform: "",
                    sourcePackage: "",
                    importedFromScreenshot: false,
                    showOnHome: dto.showOnHome,
                    createdAt: created,
                    updatedAt: updatedAt ?? created,
                    course: course
                )
                context.insert(assignment)
                byID[dto.id] = assignment
            }
        }
    }

    private static func applyTombstones(
        _ items: [StudySyncTombstoneDTO],
        semesterByID: inout [String: Semester],
        courseByID: inout [String: Course],
        examByID: inout [String: Exam],
        assignmentByID: inout [String: Assignment],
        context: ModelContext,
        now: Date
    ) {
        let grouped = Dictionary(grouping: items.filter { allowedTables.contains($0.table) }, by: { $0.table })

        for tombstone in grouped["semesters"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else { continue }
            guard let semester = semesterByID[tombstone.id] else {
                SyncTombstones.record("semesters", id: tombstone.id)
                continue
            }
            guard semester.updatedAt <= deletedAt else { continue }
            context.delete(semester)
            semesterByID.removeValue(forKey: tombstone.id)
            SyncTombstones.record("semesters", id: tombstone.id)
        }

        for tombstone in grouped["exams"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else { continue }
            guard let exam = examByID[tombstone.id] else {
                SyncTombstones.record("exams", id: tombstone.id)
                continue
            }
            guard exam.updatedAt <= deletedAt else { continue }
            context.delete(exam)
            examByID.removeValue(forKey: tombstone.id)
            SyncTombstones.record("exams", id: tombstone.id)
        }

        for tombstone in grouped["assignments"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else { continue }
            guard let assignment = assignmentByID[tombstone.id] else {
                SyncTombstones.record("assignments", id: tombstone.id)
                continue
            }
            guard assignment.updatedAt <= deletedAt else { continue }
            context.delete(assignment)
            assignmentByID.removeValue(forKey: tombstone.id)
            SyncTombstones.record("assignments", id: tombstone.id)
        }

        // Course deletions are processed last so related exam/assignment
        // tombstones still take effect before the course link is cleared.
        for tombstone in grouped["courses"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else { continue }
            guard let course = courseByID[tombstone.id] else {
                SyncTombstones.record("courses", id: tombstone.id)
                continue
            }
            guard course.updatedAt <= deletedAt else { continue }

            let removedName = course.name
            for exam in examByID.values where exam.course?.id == tombstone.id {
                exam.course = nil
                if exam.courseName.isEmpty { exam.courseName = removedName }
                exam.updatedAt = now
            }
            for assignment in assignmentByID.values where assignment.course?.id == tombstone.id {
                assignment.course = nil
                if assignment.courseName.isEmpty { assignment.courseName = removedName }
                assignment.updatedAt = now
            }
            context.delete(course)
            courseByID.removeValue(forKey: tombstone.id)
            SyncTombstones.record("courses", id: tombstone.id)
        }
    }

    private static func normalizeCurrentSemester(_ semesters: [Semester]) {
        guard !semesters.isEmpty else { return }
        let current = semesters.filter(\.isCurrent)
        if current.count == 1 { return }
        if current.count > 1 {
            let winner = current.max { $0.updatedAt < $1.updatedAt } ?? current[0]
            for semester in current where semester.id != winner.id {
                semester.isCurrent = false
            }
            return
        }
        let fallback = semesters.min { $0.startDate < $1.startDate } ?? semesters[0]
        fallback.isCurrent = true
    }

    // MARK: Verify

    static func verify(
        snapshot: StudySyncSnapshotDTO,
        totals: StudySyncTotals,
        tombstones: [StudySyncTombstoneDTO],
        context: ModelContext
    ) throws -> [String] {
        var diagnostics: [String] = []

        let semesters = fetchAll(Semester.self, context: context)
        let courses = fetchAll(Course.self, context: context)
        let exams = fetchAll(Exam.self, context: context)
        let assignments = fetchAll(Assignment.self, context: context)

        if semesters.count != totals.semesters {
            diagnostics.append("学期数量不一致：本地 \(semesters.count)，电脑端 \(totals.semesters)")
        }
        if courses.count != totals.courses {
            diagnostics.append("课程数量不一致：本地 \(courses.count)，电脑端 \(totals.courses)")
        }
        if exams.count != totals.exams {
            diagnostics.append("考试数量不一致：本地 \(exams.count)，电脑端 \(totals.exams)")
        }
        if assignments.count != totals.assignments {
            diagnostics.append("作业数量不一致：本地 \(assignments.count)，电脑端 \(totals.assignments)")
        }
        let currentCount = semesters.filter(\.isCurrent).count
        if !semesters.isEmpty, currentCount != 1 {
            diagnostics.append("当前学期标记数量为 \(currentCount)，应为 1")
        }

        let semesterByID = index(semesters, id: { $0.id })
        let courseByID = index(courses, id: { $0.id })
        let examByID = index(exams, id: { $0.id })
        let assignmentByID = index(assignments, id: { $0.id })

        let snapshotSemesterIDs = Set(snapshot.semesters.map(\.id))
        let snapshotCourseIDs = Set(snapshot.courses.map(\.id))
        let snapshotExamIDs = Set(snapshot.exams.map(\.id))
        let snapshotAssignmentIDs = Set(snapshot.assignments.map(\.id))

        for id in snapshotSemesterIDs where semesterByID[id] == nil {
            diagnostics.append("快照中的学期 \(id) 未在本地找到")
        }
        for id in snapshotCourseIDs where courseByID[id] == nil {
            diagnostics.append("快照中的课程 \(id) 未在本地找到")
        }
        for id in snapshotExamIDs where examByID[id] == nil {
            diagnostics.append("快照中的考试 \(id) 未在本地找到")
        }
        for id in snapshotAssignmentIDs where assignmentByID[id] == nil {
            diagnostics.append("快照中的作业 \(id) 未在本地找到")
        }

        let tombstonesByTable = Dictionary(
            grouping: tombstones.filter { allowedTables.contains($0.table) },
            by: { $0.table }
        )
        let tombstoneSemesterIDs = Set((tombstonesByTable["semesters"] ?? []).map(\.id))
        let tombstoneCourseIDs = Set((tombstonesByTable["courses"] ?? []).map(\.id))
        let tombstoneExamIDs = Set((tombstonesByTable["exams"] ?? []).map(\.id))
        let tombstoneAssignmentIDs = Set((tombstonesByTable["assignments"] ?? []).map(\.id))

        for id in semesterByID.keys where !snapshotSemesterIDs.contains(id) && !tombstoneSemesterIDs.contains(id) {
            diagnostics.append("本地学期 \(id) 不在电脑端快照或墓碑中")
        }
        for id in courseByID.keys where !snapshotCourseIDs.contains(id) && !tombstoneCourseIDs.contains(id) {
            diagnostics.append("本地课程 \(id) 不在电脑端快照或墓碑中")
        }
        for id in examByID.keys where !snapshotExamIDs.contains(id) && !tombstoneExamIDs.contains(id) {
            diagnostics.append("本地考试 \(id) 不在电脑端快照或墓碑中")
        }
        for id in assignmentByID.keys where !snapshotAssignmentIDs.contains(id) && !tombstoneAssignmentIDs.contains(id) {
            diagnostics.append("本地作业 \(id) 不在电脑端快照或墓碑中")
        }

        for tombstone in tombstonesByTable["semesters"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else {
                diagnostics.append("学期墓碑 \(tombstone.id) 的时间无效")
                continue
            }
            if let value = semesterByID[tombstone.id], value.updatedAt <= deletedAt {
                diagnostics.append("电脑端已删除学期 \(tombstone.id)，但本地仍存在")
            }
        }
        for tombstone in tombstonesByTable["courses"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else {
                diagnostics.append("课程墓碑 \(tombstone.id) 的时间无效")
                continue
            }
            if let value = courseByID[tombstone.id], value.updatedAt <= deletedAt {
                diagnostics.append("电脑端已删除课程 \(tombstone.id)，但本地仍存在")
            }
        }
        for tombstone in tombstonesByTable["exams"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else {
                diagnostics.append("考试墓碑 \(tombstone.id) 的时间无效")
                continue
            }
            if let value = examByID[tombstone.id], value.updatedAt <= deletedAt {
                diagnostics.append("电脑端已删除考试 \(tombstone.id)，但本地仍存在")
            }
        }
        for tombstone in tombstonesByTable["assignments"] ?? [] {
            guard let deletedAt = StudySyncDates.parseISO8601(tombstone.deletedAt) else {
                diagnostics.append("作业墓碑 \(tombstone.id) 的时间无效")
                continue
            }
            if let value = assignmentByID[tombstone.id], value.updatedAt <= deletedAt {
                diagnostics.append("电脑端已删除作业 \(tombstone.id)，但本地仍存在")
            }
        }

        return diagnostics
    }

    // MARK: Studybuddy extension snapshot

    private static func applyStudybuddyExtensions(
        snapshot: StudySyncSnapshotDTO,
        context: ModelContext,
        now: Date
    ) {
        if let flashcards = snapshot.flashcards {
            var byID = index(fetchAll(MagicCard.self, context: context), id: { $0.id })
            for dto in flashcards {
                let card: MagicCard
                if let existing = byID[dto.id] {
                    card = existing
                } else {
                    card = MagicCard(id: dto.id, title: dto.title)
                    context.insert(card)
                    byID[dto.id] = card
                }
                card.title = dto.title
                card.summary = dto.summary
                card.content = dto.content
                card.courseName = dto.courseName
                card.tags = dto.tags
                card.icon = dto.icon
                card.importance = dto.importance
                if let reviewIndex = dto.reviewIndex {
                    card.reviewIndex = min(max(reviewIndex, 1), 20)
                }
                card.mastery = dto.mastery
                card.viewCount = dto.viewCount
                card.quizCount = dto.quizCount
                card.quizTargetCount = dto.quizTargetCount
                if !dto.backgroundValue.isEmpty {
                    card.backgroundValue = dto.backgroundValue
                }
                if let color1 = dto.backgroundColor1 { card.backgroundColor1 = color1 }
                if let color2 = dto.backgroundColor2 { card.backgroundColor2 = color2 }
                if let angle = dto.backgroundAngle { card.backgroundAngle = angle }
                if !dto.backgroundKind.isEmpty {
                    card.backgroundKind = dto.backgroundKind
                    if dto.backgroundKind == "svg" {
                        if let svg = dto.backgroundSVG { card.backgroundSVG = svg }
                    }
                }
                if let svg = dto.backgroundSVG, !svg.isEmpty {
                    card.backgroundKind = "svg"
                    card.backgroundSVG = svg
                }
                if let base64 = dto.backgroundImageBase64,
                   let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
                   !data.isEmpty {
                    let rawExt = (dto.backgroundImageExtension ?? "jpg").lowercased()
                    let ext = rawExt.filter { $0.isLetter || $0.isNumber }
                    let safeID = card.id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
                    let fileName = "sync-\(safeID.isEmpty ? UUID().uuidString : safeID).\(ext.isEmpty ? "jpg" : ext)"
                    LumenFiles.ensureDirectories()
                    let destination = LumenFiles.magicURL(fileName)
                    if !FileManager.default.fileExists(atPath: destination.path)
                        || FileManager.default.contents(atPath: destination.path) != data {
                        try? data.write(to: destination, options: .atomic)
                    }
                    card.backgroundKind = "image"
                    card.backgroundImageName = fileName
                    card.backgroundSVG = ""
                }
                card.attachmentNames = dto.attachmentNames
                card.questionsJSON = dto.questionsJSON
                card.sourceTitle = dto.sourceTitle
                card.chapter = dto.chapter
                card.page = dto.page
                card.sourceURL = dto.sourceURL
                card.reviewDate = StudySyncDates.parseISO8601(dto.reviewDate)
                card.isFavorite = dto.isFavorite
                card.isPinned = dto.isPinned
                card.relatedCardIDs = dto.relatedCardIDs
                card.secondaryTitle = dto.secondaryTitle
                card.secondaryContent = dto.secondaryContent
                card.formulaMode = dto.formulaMode
                card.createdAt = StudySyncDates.parseISO8601(dto.createdAt) ?? now
                card.updatedAt = StudySyncDates.parseISO8601(dto.updatedAt) ?? card.createdAt
                card.lastReviewedAt = StudySyncDates.parseISO8601(dto.lastReviewedAt)
            }
        }

        if let questions = snapshot.questions {
            var byID = index(fetchAll(StudyQuestion.self, context: context), id: { $0.id })
            for dto in questions {
                let question: StudyQuestion
                if let existing = byID[dto.id] {
                    question = existing
                } else {
                    question = StudyQuestion(id: dto.id)
                    context.insert(question)
                    byID[dto.id] = question
                }
                question.courseName = dto.courseName
                question.title = dto.title
                question.typeRaw = dto.typeRaw
                question.stem = dto.stem
                question.options = dto.options
                question.answer = dto.answer
                question.answerBoolean = dto.answerBoolean
                let previousBlanks = question.blanks
                question.blanks = dto.blanks
                if let blankGroups = dto.blankGroups {
                    question.blankGroups = blankGroups
                } else if question.type == .blank, dto.blanks != previousBlanks {
                    question.blankGroupsJSON = ""
                }
                question.analysis = dto.analysis
                question.hint = dto.hint
                question.source = dto.source
                question.classicLevelRaw = dto.classicLevelRaw
                question.difficulty = dto.difficulty
                if let reviewIndex = dto.reviewIndex {
                    question.reviewIndex = max(Int(reviewIndex.rounded()), 1)
                    question.reviewIndexDecimal = max(reviewIndex, 1)
                }
                question.score = dto.score
                question.tags = dto.tags
                question.favorite = dto.favorite
                question.pinned = dto.pinned
                question.needsReview = dto.needsReview
                question.answerSourceRaw = dto.answerSourceRaw
                question.answerConfidenceRaw = dto.answerConfidenceRaw
                question.reviewNote = dto.reviewNote
                if let flashcardIDs = dto.flashcardIDs {
                    question.flashcardIDs = flashcardIDs
                }
                if let imageFileNames = dto.imageFileNames {
                    question.imageFileNames = imageFileNames
                }
                if let attachmentNames = dto.attachmentNames {
                    question.attachmentNames = attachmentNames
                }
                if let folderID = dto.folderID {
                    question.folderID = folderID
                }
                question.createdAt = StudySyncDates.parseISO8601(dto.createdAt) ?? now
                question.updatedAt = StudySyncDates.parseISO8601(dto.updatedAt) ?? question.createdAt
            }
        }

        if let records = snapshot.testSessions {
            var byID = index(fetchAll(StudyQuizRecord.self, context: context), id: { $0.id })
            for dto in records {
                let record: StudyQuizRecord
                if let existing = byID[dto.id] {
                    record = existing
                } else {
                    record = StudyQuizRecord(
                        id: dto.id,
                        kind: dto.kindRaw,
                        startedAt: StudySyncDates.parseISO8601(dto.startedAt) ?? now,
                        finishedAt: StudySyncDates.parseISO8601(dto.finishedAt) ?? now,
                        total: dto.total,
                        correct: dto.correct,
                        wrong: dto.wrong,
                        questionIDs: dto.questionIDs
                    )
                    context.insert(record)
                    byID[dto.id] = record
                }
                record.kindRaw = dto.kindRaw
                record.startedAt = StudySyncDates.parseISO8601(dto.startedAt) ?? record.startedAt
                record.finishedAt = StudySyncDates.parseISO8601(dto.finishedAt) ?? record.finishedAt
                record.total = dto.total
                record.correct = dto.correct
                record.wrong = dto.wrong
                record.questionIDs = dto.questionIDs
                record.detailJSON = dto.detailJSON
                if let title = dto.title { record.title = title }
                if let defaultTitle = dto.defaultTitle { record.defaultTitle = defaultTitle }
                if let retryKindRaw = dto.retryKindRaw { record.retryKindRaw = retryKindRaw }
                if let parentSessionID = dto.parentSessionID { record.parentSessionID = parentSessionID }
                if let replayOf = dto.replayOf { record.replayOf = replayOf }
                if let statusRaw = dto.statusRaw { record.statusRaw = statusRaw }
                if let elapsedMs = dto.elapsedMs { record.elapsedMs = max(elapsedMs, 0) }
                if let endReasonRaw = dto.endReasonRaw { record.endReasonRaw = endReasonRaw }
                if let updatedAt = dto.updatedAt {
                    record.updatedAt = StudySyncDates.parseISO8601(updatedAt) ?? record.updatedAt
                }
            }
        }

        if let mistakes = snapshot.mistakes {
            var byID = index(fetchAll(Mistake.self, context: context), id: { $0.id })
            for dto in mistakes {
                let mistake: Mistake
                if let existing = byID[dto.id] {
                    mistake = existing
                } else {
                    mistake = Mistake(id: dto.id)
                    context.insert(mistake)
                    byID[dto.id] = mistake
                }
                mistake.courseName = dto.courseName
                mistake.questionTypeRaw = dto.questionTypeRaw
                mistake.stem = dto.stem
                mistake.options = dto.options
                mistake.answer = dto.answer
                if let blankGroups = dto.blankGroups {
                    mistake.blankGroups = blankGroups
                }
                mistake.explanation = dto.explanation
                mistake.imageFileNames = dto.imageFileNames
                mistake.createdAt = StudySyncDates.parseISO8601(dto.createdAt) ?? now
                mistake.reviewCount = dto.reviewCount
                mistake.correctCount = dto.correctCount
                mistake.lastReviewedAt = StudySyncDates.parseISO8601(dto.lastReviewedAt) ?? now
                if let userAnswer = dto.userAnswer { mistake.userAnswer = userAnswer }
                if let errorTags = dto.errorTags { mistake.errorTags = errorTags }
                if let errorAnalysis = dto.errorAnalysis { mistake.errorAnalysis = errorAnalysis }
                if let addedByRaw = dto.addedByRaw { mistake.addedByRaw = addedByRaw }
                if let questionID = dto.questionID { mistake.questionID = questionID }
                if let wrongCount = dto.wrongCount { mistake.wrongCount = max(wrongCount, 0) }
                if let masteredAt = dto.masteredAt {
                    mistake.masteredAt = StudySyncDates.parseISO8601(masteredAt)
                }
                if let lastWrongAt = dto.lastWrongAt {
                    mistake.lastWrongAt = StudySyncDates.parseISO8601(lastWrongAt)
                }
                if let lastCorrectAt = dto.lastCorrectAt {
                    mistake.lastCorrectAt = StudySyncDates.parseISO8601(lastCorrectAt)
                }
                if let correctStreak = dto.correctStreak { mistake.correctStreak = max(correctStreak, 0) }
                if let sourceSessionIDs = dto.sourceSessionIDs { mistake.sourceSessionIDs = sourceSessionIDs }
                if let note = dto.note { mistake.note = note }
            }
        }

        if let folders = snapshot.questionFolders {
            var byID = index(fetchAll(StudyQuestionFolder.self, context: context), id: { $0.id })
            for dto in folders {
                let folder: StudyQuestionFolder
                if let existing = byID[dto.id] {
                    folder = existing
                } else {
                    folder = StudyQuestionFolder(
                        id: dto.id,
                        courseName: dto.courseName,
                        source: dto.source,
                        parentID: dto.parentID,
                        name: dto.name,
                        createdAt: StudySyncDates.parseISO8601(dto.createdAt) ?? now,
                        updatedAt: StudySyncDates.parseISO8601(dto.updatedAt) ?? now
                    )
                    context.insert(folder)
                    byID[dto.id] = folder
                }
                folder.courseName = dto.courseName
                folder.source = dto.source
                folder.parentID = dto.parentID
                folder.name = dto.name
                folder.createdAt = StudySyncDates.parseISO8601(dto.createdAt) ?? folder.createdAt
                folder.updatedAt = StudySyncDates.parseISO8601(dto.updatedAt) ?? folder.updatedAt
            }
        }

        if let decks = snapshot.vocabDecks {
            var byID = index(fetchAll(VocabDeck.self, context: context), id: { $0.id })
            for dto in decks {
                let deck: VocabDeck
                if let existing = byID[dto.id] {
                    deck = existing
                } else {
                    deck = VocabDeck(id: dto.id, name: dto.name)
                    context.insert(deck)
                    byID[dto.id] = deck
                }
                deck.name = dto.name
                deck.summary = dto.summary
                deck.difficulty = dto.difficulty
                deck.author = dto.author
                deck.kindRaw = dto.kindRaw
                deck.isBuiltIn = dto.isBuiltIn
                deck.cover = dto.cover
                deck.browseCount = dto.browseCount
                deck.studyRounds = dto.studyRounds
                deck.createdAt = StudySyncDates.parseISO8601(dto.createdAt) ?? now
                deck.updatedAt = StudySyncDates.parseISO8601(dto.updatedAt) ?? deck.createdAt
            }
        }

        if let words = snapshot.vocabWords {
            let decks = index(fetchAll(VocabDeck.self, context: context), id: { $0.id })
            var byID = index(fetchAll(VocabWord.self, context: context), id: { $0.id })
            for dto in words {
                let word: VocabWord
                if let existing = byID[dto.id] {
                    word = existing
                } else {
                    word = VocabWord(id: dto.id, term: dto.term, meaning: dto.meaning)
                    context.insert(word)
                    byID[dto.id] = word
                }
                word.term = dto.term
                word.meaning = dto.meaning
                word.phonetic = dto.phonetic
                word.partOfSpeech = dto.partOfSpeech
                word.tags = dto.tags
                word.example = dto.example
                word.exampleTranslation = dto.exampleTranslation
                word.seenCount = dto.seenCount
                word.correctCount = dto.correctCount
                word.wrongCount = dto.wrongCount
                word.forgotCount = dto.forgotCount
                word.unmasteredCount = dto.unmasteredCount
                word.createdAt = StudySyncDates.parseISO8601(dto.createdAt) ?? now
                word.updatedAt = StudySyncDates.parseISO8601(dto.updatedAt) ?? word.createdAt
                word.deck = dto.deckID.flatMap { decks[$0] }
            }
        }
    }

    // MARK: Helpers

    private static func fetchAll<T: PersistentModel>(_ type: T.Type, context: ModelContext) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    private static func index<T: AnyObject>(_ items: [T], id: (T) -> String) -> [String: T] {
        var result: [String: T] = [:]
        for item in items {
            result[id(item)] = item
        }
        return result
    }
}
