import SwiftUI
import SwiftData

struct GradebookView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Exam.date) private var exams: [Exam]
    @Query(sort: \GradeRecord.createdAt, order: .reverse) private var records: [GradeRecord]
    @Query(sort: \Semester.startDate, order: .reverse) private var semesters: [Semester]

    @State private var editingRecord: GradeRecord?
    @State private var addingForExam: Exam?
    @State private var showAdd = false

    private var gradedIDs: Set<String> {
        Set(records.compactMap(\.examID))
    }

    private var pendingExams: [Exam] {
        exams.filter { ($0.done || $0.endDateTime < .now) && !gradedIDs.contains($0.id) }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            Section {
                if pendingExams.isEmpty {
                    Text("没有待记录成绩的已完成考试")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                } else {
                    ForEach(pendingExams) { exam in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(exam.title).font(.subheadline.weight(.semibold))
                                Text([exam.effectiveCourseName, semesterName(for: exam.date)].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkTertiary)
                            }
                            Spacer()
                            Button("记录成绩") {
                                editingRecord = nil
                                addingForExam = exam
                                showAdd = true
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.bordered)
                            .tint(Color.lumenAccent)
                        }
                    }
                }
            } header: {
                Text("待记录 · \(pendingExams.count)")
            } footer: {
                Text("已完成的考试会自动出现在这里；记录后不再重复提醒。")
            }

            Section("成绩记录 · \(records.count)") {
                if records.isEmpty {
                    Text("还没有成绩记录").foregroundStyle(Color.lumenInkTertiary)
                }
                ForEach(records) { record in
                    Button {
                        editingRecord = record
                        addingForExam = nil
                        showAdd = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(record.title).foregroundStyle(Color.lumenInk)
                                Text([record.courseName, semesterName(id: record.semesterID)].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkTertiary)
                            }
                            Spacer()
                            Text("\(record.score, specifier: "%.1f") / \(record.maxScore, specifier: "%.0f")")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(record.percentage >= 60 ? Color.lumenMint : Color.lumenCoral)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { indexes in
                    for index in indexes { context.delete(records[index]) }
                    try? context.save()
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("成绩本")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingRecord = nil
                    addingForExam = nil
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加成绩")
            }
        }
        .sheet(isPresented: $showAdd) {
            GradeRecordForm(
                record: editingRecord,
                exam: addingForExam,
                semesters: semesters
            ) { title, course, semesterID, score, maxScore in
                if let record = editingRecord {
                    record.title = title
                    record.courseName = course
                    record.semesterID = semesterID
                    record.score = score
                    record.maxScore = maxScore
                    record.updatedAt = .now
                } else {
                    context.insert(GradeRecord(
                        examID: addingForExam?.id,
                        title: title,
                        courseName: course,
                        semesterID: semesterID,
                        score: score,
                        maxScore: maxScore
                    ))
                }
                try? context.save()
                toast.show("成绩已保存")
            }
            .presentationDetents([.medium, .large])
        }
        .task {
            ExamLifecycle.markOverdueDone(exams: exams, context: context)
        }
    }

    private func semesterName(for date: Date) -> String {
        semesters.first(where: { semester in
            let end = Calendar.current.date(byAdding: .weekOfYear, value: semester.totalWeeks, to: semester.startDate) ?? semester.startDate
            return date >= semester.startDate && date <= end
        })?.name ?? semesters.active?.name ?? ""
    }

    private func semesterName(id: String?) -> String {
        guard let id else { return "" }
        return semesters.first(where: { $0.id == id })?.name ?? ""
    }
}

private struct GradeRecordForm: View {
    let record: GradeRecord?
    let exam: Exam?
    let semesters: [Semester]
    let onSave: (String, String, String?, Double, Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var course: String
    @State private var semesterID: String?
    @State private var score: String
    @State private var maxScore: String

    init(record: GradeRecord?, exam: Exam?, semesters: [Semester], onSave: @escaping (String, String, String?, Double, Double) -> Void) {
        self.record = record
        self.exam = exam
        self.semesters = semesters
        self.onSave = onSave
        _title = State(initialValue: record?.title ?? exam?.title ?? "")
        _course = State(initialValue: record?.courseName ?? exam?.effectiveCourseName ?? "")
        _semesterID = State(initialValue: record?.semesterID ?? semesters.active?.id)
        _score = State(initialValue: record.map { String(format: "%.1f", $0.score) } ?? "")
        _maxScore = State(initialValue: record.map { String(format: "%.0f", $0.maxScore) } ?? "100")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("考试") {
                    TextField("名称", text: $title)
                    TextField("课程", text: $course)
                    Picker("学期", selection: $semesterID) {
                        Text("未指定").tag(String?.none)
                        ForEach(semesters) { semester in
                            Text(semester.name).tag(Optional(semester.id))
                        }
                    }
                }
                Section("成绩") {
                    TextField("得分", text: $score)
                        .keyboardType(.decimalPad)
                    TextField("满分", text: $maxScore)
                        .keyboardType(.decimalPad)
                }
                if exam == nil {
                    Text("手动添加的成绩不会同步到日程或考试列表。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            .navigationTitle(record == nil ? "添加成绩" : "编辑成绩")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmedTitle.isEmpty,
                              let value = Double(score),
                              let maximum = Double(maxScore), maximum > 0 else { return }
                        onSave(trimmedTitle, course.trimmingCharacters(in: .whitespacesAndNewlines), semesterID, value, maximum)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
