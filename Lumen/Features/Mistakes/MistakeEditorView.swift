import SwiftUI
import SwiftData
import PhotosUI
import UIKit

// MARK: - Mistake editor
//
// Text fields plus up to four photos. The photo pipeline is local: images are
// saved into the app container and Vision fills the stem on demand.

struct MistakeEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \Course.name) private var courses: [Course]

    @State private var courseID: String?
    @State private var type: MistakeQuestionType = .choice
    @State private var stem = ""
    @State private var options = ["", "", "", ""]
    @State private var answer = ""
    @State private var explanation = ""
    @State private var userAnswer = ""
    @State private var errorTags = ""
    @State private var errorAnalysis = ""
    @State private var images: [UIImage] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isRecognizing = false

    private var canSave: Bool {
        !stem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Form {
            Section("题目") {
                Picker("所属课程", selection: $courseID) {
                    Text("不关联课程").tag(String?.none)
                    ForEach(courses) { course in
                        Text(course.name).tag(String?.some(course.id))
                    }
                }
                .pickerStyle(.navigationLink)

                Picker("题型", selection: $type) {
                    ForEach(MistakeQuestionType.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: type) { _, newValue in
                    if newValue != .choice { options = [] }
                    if newValue == .choice, options.isEmpty { options = ["", "", "", ""] }
                }

                TextField("题干", text: $stem, axis: .vertical)
                    .lineLimit(3...8)
            }

            if type == .choice {
                Section("选项") {
                    ForEach(options.indices, id: \.self) { index in
                        HStack(spacing: LumenSpacing.sm) {
                            Text(letter(index))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.lumenInkSecondary)
                                .frame(width: 18)
                            TextField("选项 \(letter(index))", text: Binding(
                                get: { options[index] },
                                set: { options[index] = $0 }
                            ))
                        }
                    }
                    .onDelete { offsets in
                        options.remove(atOffsets: offsets)
                    }
                    Button {
                        options.append("")
                    } label: {
                        Label("添加选项", systemImage: "plus.circle")
                    }
                    .disabled(options.count >= 8)
                }
            }

            Section("答案与解析") {
                TextField("正确答案", text: $answer)
                TextField("解析 / 易错点", text: $explanation, axis: .vertical)
                    .lineLimit(3...6)
            }

            Section("错题记录") {
                TextField("我的错答（可留空）", text: $userAnswer, axis: .vertical)
                    .lineLimit(2...4)
                TextField("错因标签（逗号分隔）", text: $errorTags)
                TextField("错因分析（可留空）", text: $errorAnalysis, axis: .vertical)
                    .lineLimit(2...5)
            }

            Section("题图") {
                if !images.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: LumenSpacing.sm) {
                            ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 96, height: 96)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    Button {
                                        images.remove(at: index)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.white, Color.black.opacity(0.55))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(4)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                PhotosPicker(selection: $pickerItems, maxSelectionCount: 4, matching: .images) {
                    Label("添加照片", systemImage: "photo.on.rectangle.angled")
                }
                .onChange(of: pickerItems) { _, items in
                    Task { await loadImages(items) }
                }

                Button {
                    recognizeFirstImage()
                } label: {
                    if isRecognizing {
                        HStack { ProgressView(); Text("识别中…") }
                    } else {
                        Label("从照片识别题干", systemImage: "text.viewfinder")
                    }
                }
                .disabled(images.isEmpty || isRecognizing)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("录入错题")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(!canSave)
            }
        }
    }

    private func letter(_ index: Int) -> String {
        String(UnicodeScalar(UInt8(65 + min(index, 25))))
    }

    private func loadImages(_ items: [PhotosPickerItem]) async {
        var loaded: [UIImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                loaded.append(image)
            }
        }
        if !loaded.isEmpty {
            images.append(contentsOf: loaded)
        }
        pickerItems = []
    }

    private func recognizeFirstImage() {
        guard let image = images.first else { return }
        isRecognizing = true
        Task {
            defer { isRecognizing = false }
            do {
                let text = try await OCRService.recognizeText(in: image)
                let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty else { return }
                stem = stem.isEmpty ? cleaned : stem + "\n" + cleaned
                toast.show("已识别 \(cleaned.count) 个字符")
            } catch {
                toast.show("识别失败：\(error.localizedDescription)")
            }
        }
    }

    private func save() {
        let trimmedStem = stem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedStem.isEmpty else { return }

        var fileNames: [String] = []
        for image in images {
            if let name = LumenFiles.saveImage(image) {
                fileNames.append(name)
            }
        }

        let course = courses.first { $0.id == courseID }
        let mistake = Mistake(
            courseName: course?.name ?? "",
            questionType: type,
            stem: trimmedStem,
            options: type == .choice ? options.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } : [],
            answer: answer.trimmingCharacters(in: .whitespacesAndNewlines),
            explanation: explanation.trimmingCharacters(in: .whitespacesAndNewlines),
            imageFileNames: fileNames,
            userAnswer: userAnswer.trimmingCharacters(in: .whitespacesAndNewlines),
            errorTags: errorTags.split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "、" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            errorAnalysis: errorAnalysis.trimmingCharacters(in: .whitespacesAndNewlines),
            addedByRaw: "manual",
            course: course
        )
        context.insert(mistake)
        try? context.save()
        toast.show("错题已保存")
        dismiss()
    }
}
