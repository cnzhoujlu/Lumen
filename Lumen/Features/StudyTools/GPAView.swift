import SwiftUI
import Foundation
import SwiftData

// MARK: - GPA

enum GPAScale: String, CaseIterable, Identifiable {
    case four = "4.0"
    case five = "5.0"

    var id: String { rawValue }
    var title: String { rawValue == "5.0" ? "5.0 制" : "4.0 制" }

    func point(for score: Double) -> Double {
        let table4: [(Double, Double)] = [
            (90, 4.0), (85, 3.7), (82, 3.3), (78, 3.0), (75, 2.7),
            (72, 2.3), (68, 2.0), (64, 1.5), (60, 1.0)
        ]
        let table5: [(Double, Double)] = [
            (90, 5.0), (85, 4.5), (82, 4.0), (78, 3.5), (75, 3.0),
            (72, 2.5), (68, 2.0), (64, 1.5), (60, 1.0)
        ]
        let table = self == .five ? table5 : table4
        for (minimum, point) in table where score >= minimum {
            return point
        }
        return 0
    }
}

struct GPACalculatorView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \GPARecord.createdAt, order: .reverse) private var records: [GPARecord]
    @Query private var preferences: [AppPreferences]

    @State private var editorRecord: GPARecord?
    @State private var showEditor = false

    private var scale: GPAScale {
        GPAScale(rawValue: preferences.first?.gpaScaleRaw ?? "4.0") ?? .four
    }

    private var totalCredits: Double {
        records.reduce(0) { $0 + max($1.credits, 0) }
    }

    private var gpa: Double {
        guard totalCredits > 0 else { return 0 }
        let points = records.reduce(0) { $0 + max($1.credits, 0) * $1.gradePoint }
        return points / totalCredits
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                summaryCard

                HStack {
                    Text("课程成绩")
                        .font(.headline)
                    Spacer()
                    Button {
                        editorRecord = nil
                        showEditor = true
                    } label: {
                        Label("添加", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                    }
                }

                if records.isEmpty {
                    LumenEmptyState(
                        title: "还没有成绩",
                        message: "录入课程、学分和成绩，Lumen 会自动计算加权 GPA。",
                        systemImage: "graduationcap",
                        actionTitle: "添加第一门课"
                    ) {
                        editorRecord = nil
                        showEditor = true
                    }
                    .lumenCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(records) { record in
                            Button {
                                editorRecord = record
                                showEditor = true
                            } label: {
                                GPArow(record: record)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    delete(record)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                            if record.id != records.last?.id { LumenHairline() }
                        }
                    }
                    .lumenCard(padding: LumenSpacing.md)
                }

                Text("GPA 默认仅保存在本机。计算方式为学分加权平均，结果仅供参考，不构成学业建议。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("GPA 计算器")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) {
            GPAEntryEditor(record: editorRecord, scale: scale) { name, credits, score, semester in
                save(name: name, credits: credits, score: score, semester: semester)
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var summaryCard: some View {
        VStack(spacing: LumenSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("加权 GPA")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text(String(format: "%.2f", gpa))
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lumenInk)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(scale.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenAccent)
                    Text("\(records.count) 门 · \(String(format: "%.1f", totalCredits)) 学分")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text("仅本机")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.lumenSurfaceAlt)
                    Capsule()
                        .fill(LinearGradient(colors: [Color.lumenAccent, Color.lumenViolet], startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * min(max(gpa / (scale == .five ? 5 : 4), 0), 1))
                }
            }
            .frame(height: 8)
        }
        .lumenCard()
    }

    private func save(name: String, credits: Double, score: Double, semester: String) {
        let point = scale.point(for: score)
        if let record = editorRecord {
            record.courseName = name
            record.credits = credits
            record.score = score
            record.gradePoint = point
            record.semester = semester
            record.updatedAt = .now
        } else {
            context.insert(
                GPARecord(
                    courseName: name,
                    credits: credits,
                    score: score,
                    gradePoint: point,
                    semester: semester
                )
            )
        }
        try? context.save()
        showEditor = false
        toast.show("成绩已保存")
    }

    private func delete(_ record: GPARecord) {
        context.delete(record)
        try? context.save()
        toast.show("已删除")
    }
}

private struct GPArow: View {
    let record: GPARecord

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.courseName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.lumenInk)
                Text("\(String(format: "%.1f", record.credits)) 学分\(record.semester.isEmpty ? "" : " · \(record.semester)")")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(record.score))")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Color.lumenInk)
                Text(String(format: "%.1f", record.gradePoint))
                    .font(.caption2)
                    .foregroundStyle(Color.lumenAccent)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

private struct GPAEntryEditor: View {
    let record: GPARecord?
    let scale: GPAScale
    let onSave: (String, Double, Double, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var credits = ""
    @State private var score = ""
    @State private var semester = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("课程名称", text: $name)
                    TextField("学分", text: $credits).keyboardType(.decimalPad)
                    TextField("成绩（0–100）", text: $score).keyboardType(.decimalPad)
                    TextField("学期（可选）", text: $semester)
                } footer: {
                    if let error { Text(error).foregroundStyle(Color.lumenCoral) }
                }
            }
            .navigationTitle(record == nil ? "添加成绩" : "编辑成绩")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { submit() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard let record else { return }
                name = record.courseName
                credits = String(record.credits)
                score = String(Int(record.score))
                semester = record.semester
            }
        }
    }

    private func submit() {
        guard let credit = Double(credits), credit > 0 else {
            error = "请输入大于 0 的学分"
            return
        }
        guard let value = Double(score), (0...100).contains(value) else {
            error = "成绩需要在 0–100 之间"
            return
        }
        onSave(name.trimmingCharacters(in: .whitespaces), credit, value, semester.trimmingCharacters(in: .whitespaces))
        dismiss()
    }
}
