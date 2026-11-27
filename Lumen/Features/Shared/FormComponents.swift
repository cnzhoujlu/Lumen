import Foundation
import SwiftUI
import SwiftData

// MARK: - Reminder offsets editor
//
// The switch chooses between "use the global template" (nil) and an explicit
// per-item list, exactly like the Android editor. Pills are 44 pt tall so they
// stay hittable, and the summary line always states what will actually fire.

struct ReminderOffsetsEditor: View {
    let title: String
    let value: [Int]?
    let defaultOffsets: [Int]
    var onChange: ([Int]?) -> Void

    private var usingDefault: Bool { value == nil }
    private var selected: [Int] { value ?? defaultOffsets }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Toggle(isOn: Binding(
                get: { usingDefault },
                set: { useDefault in
                    onChange(useDefault ? nil : defaultOffsets)
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.lumenInk)
                    Text(usingDefault ? "使用全局模板" : "单独设置本项目")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }
            .tint(Color.lumenAccent)

            if usingDefault {
                Text(
                    defaultOffsets.isEmpty
                        ? "全局模板当前没有启用提醒点。"
                        : "默认：" + defaultOffsets.sorted(by: >).map(ReminderText.offsetLabel).joined(separator: "、")
                )
                .font(.caption)
                .foregroundStyle(Color.lumenInkTertiary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(ReminderPreset.editable, id: \.self) { minutes in
                            FilterChip(
                                title: ReminderText.offsetLabel(minutes),
                                isSelected: selected.contains(minutes)
                            ) {
                                var next = selected
                                if let index = next.firstIndex(of: minutes) {
                                    next.remove(at: index)
                                } else {
                                    next.append(minutes)
                                }
                                onChange(Array(Set(next)).sorted(by: >))
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)

                Text(
                    selected.isEmpty
                        ? "没有勾选提醒点，本项目不会发送系统通知。"
                        : "已选：" + selected.sorted(by: >).map(ReminderText.offsetLabel).joined(separator: "、")
                )
                .font(.caption)
                .foregroundStyle(selected.isEmpty ? Color.lumenInkSecondary : Color.lumenAccent)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Course row

struct CoursePickerRows: View {
    let courses: [Course]
    @Binding var selectedCourseID: String?

    var body: some View {
        Picker("所属课程", selection: $selectedCourseID) {
            Text("不关联课程").tag(String?.none)
            ForEach(courses) { course in
                Text(course.name).tag(String?.some(course.id))
            }
        }
        .pickerStyle(.navigationLink)
    }

    func selectedName(in courses: [Course]) -> String {
        courses.first { $0.id == selectedCourseID }?.name ?? ""
    }
}

// MARK: - Time helpers for forms

enum TimeFields {
    /// A Date that carries only the time-of-day, anchored to today. `DatePicker`
    /// with `.hourAndMinute` then behaves like a clock picker with no date risk.
    static func date(forMinute minute: Int) -> Date {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .minute, value: minute, to: start) ?? start
    }

    static func minute(from date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
