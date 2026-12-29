import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import AVFoundation
import Foundation

struct TripEditorView: View {
    private static let accentPalette = [
        "8E7CFF", "4B9BFF", "E575C5", "F09A4A", "34BFA1", "EF6B73"
    ]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    let trip: Trip?

    @State private var title = ""
    @State private var summary = ""
    @State private var destinationName = ""
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var coverImage: UIImage?
    @State private var coverTouched = false
    @State private var coverItem: PhotosPickerItem?
    @State private var showCamera = false

    init(trip: Trip? = nil) {
        self.trip = trip
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        _title = State(initialValue: trip?.title ?? "")
        _summary = State(initialValue: trip?.summary ?? "")
        _destinationName = State(initialValue: trip?.destinationName ?? "")
        _startDate = State(initialValue: trip?.startDate ?? today)
        _endDate = State(initialValue: trip?.endDate ?? calendar.date(byAdding: .day, value: 3, to: today) ?? today)
        if let name = trip?.coverFileName, !name.isEmpty {
            _coverImage = State(initialValue: UIImage(contentsOfFile: LumenFiles.tripCoverURL(name).path))
        } else {
            _coverImage = State(initialValue: nil)
        }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && Calendar.current.startOfDay(for: endDate) >= Calendar.current.startOfDay(for: startDate)
    }

    var body: some View {
        TripPremiumGate {
            editorForm
        }
    }

    private var editorForm: some View {
        Form {
            Section {
                coverEditor
            } header: {
                Text("封面")
            } footer: {
                Text("支持从相册选择或直接拍照；封面保存在本机，不参与云同步。")
            }

            Section("旅程信息") {
                TextField("旅程标题", text: $title, prompt: Text("例如：东京春日散步"))
                TextField("目的地", text: $destinationName, prompt: Text("例如：日本 · 东京"))
                TextField("旅程简介", text: $summary, axis: .vertical)
                    .lineLimit(3...6)
            }

            Section {
                DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                DatePicker("结束日期", selection: $endDate, displayedComponents: .date)
                if Calendar.current.startOfDay(for: endDate) < Calendar.current.startOfDay(for: startDate) {
                    Label("结束日期不能早于开始日期", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                }
            } header: {
                Text("旅程时间")
            } footer: {
                Text("主页旅程卡片会在进行中显示“第 X/Y 天”，结束后自动消失；旅程内的事件仍会保留在时间线历史中。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(trip == nil ? "新建旅程" : "编辑旅程")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存", action: save)
                    .disabled(!canSave)
            }
        }
        .onChange(of: coverItem) { _, item in
            loadCover(item)
        }
        .fullScreenCover(isPresented: $showCamera) {
            TripCameraPicker(isPresented: $showCamera) { image in
                coverImage = image
                coverTouched = true
            }
        }
    }

    private var coverEditor: some View {
        VStack(spacing: LumenSpacing.md) {
            Group {
                if let coverImage {
                    Image(uiImage: coverImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [Color.lumenViolet, Color.lumenAccent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: "airplane.departure")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            }
            .frame(width: 156, height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )
            .frame(maxWidth: .infinity)

            HStack(spacing: LumenSpacing.sm) {
                PhotosPicker(selection: $coverItem, matching: .images) {
                    Label("从相册选择", systemImage: "photo.on.rectangle")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.bordered)

                Button {
                    openCamera()
                } label: {
                    Label("拍照", systemImage: "camera.fill")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.bordered)
            }

            if coverImage != nil {
                Button(role: .destructive) {
                    coverImage = nil
                    coverTouched = true
                } label: {
                    Label("移除封面", systemImage: "trash")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, LumenSpacing.sm)
    }

    private func loadCover(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                await MainActor.run {
                    coverImage = image
                    coverTouched = true
                    coverItem = nil
                }
            }
        }
    }

    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            toast.show("此设备没有可用相机，请从相册选择封面")
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showCamera = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted {
                        showCamera = true
                    } else {
                        toast.show("没有相机权限，请在系统设置中允许 Lumen 使用相机")
                    }
                }
            }
        default:
            toast.show("没有相机权限，请在系统设置中允许 Lumen 使用相机")
        }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSave else { return }
        let target: Trip
        if let trip {
            target = trip
        } else {
            target = Trip()
            context.insert(target)
        }
        if target.accentHex.isEmpty {
            let index = target.id.unicodeScalars.reduce(0) {
                ($0 + Int($1.value)) % Self.accentPalette.count
            }
            target.accentHex = Self.accentPalette[index]
        }

        if coverTouched {
            let oldName = target.coverFileName
            if let coverImage, let newName = LumenFiles.saveTripCoverImage(coverImage) {
                if !oldName.isEmpty, oldName != newName {
                    LumenFiles.deleteTripCoverImage(named: oldName)
                }
                target.coverFileName = newName
            } else {
                if !oldName.isEmpty {
                    LumenFiles.deleteTripCoverImage(named: oldName)
                }
                target.coverFileName = ""
            }
        }

        target.title = cleanTitle
        target.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        target.destinationName = destinationName.trimmingCharacters(in: .whitespacesAndNewlines)
        target.startDate = Calendar.current.startOfDay(for: startDate)
        target.endDate = Calendar.current.startOfDay(for: endDate)
        target.updatedAt = .now
        try? context.save()
        toast.show(trip == nil ? "旅程已创建" : "旅程已更新")
        dismiss()
    }
}

// MARK: - Camera

struct TripCameraPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onImage: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: TripCameraPicker

        init(_ parent: TripCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.isPresented = false
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.isPresented = false
        }
    }
}
