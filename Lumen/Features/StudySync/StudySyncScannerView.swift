import SwiftUI
import AVFoundation
import UIKit

struct StudySyncScannerView: View {
    let onCode: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                StudySyncQRScannerRepresentable(
                    onCode: { code in
                        onCode(code)
                        dismiss()
                    },
                    onError: { errorMessage = $0 }
                )
                .ignoresSafeArea()

                VStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 26, weight: .semibold))
                        Text("扫描电脑上的 Lumen 同步二维码")
                            .font(.headline)
                        Text("请确保手机和电脑连接同一个 Wi-Fi")
                            .font(.caption)
                            .opacity(0.7)
                        Text("在电脑端打开「学期和课程 → 扫码双端同步」")
                            .font(.caption2)
                            .opacity(0.55)
                    }
                    .foregroundStyle(.white)
                    .padding(.bottom, 34)
                }

                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                    .frame(width: 230, height: 230)
                    .overlay(alignment: .topLeading) {
                        Text("对准二维码")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .offset(y: -24)
                    }
            }
            .navigationTitle("扫描二维码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(.white)
                }
            }
            .alert("无法使用相机", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("好") { dismiss() }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }
}

private struct StudySyncQRScannerRepresentable: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onError: (String) -> Void

    func makeUIViewController(context: Context) -> StudySyncScannerController {
        let controller = StudySyncScannerController()
        controller.onCode = onCode
        controller.onError = onError
        return controller
    }

    func updateUIViewController(_ uiViewController: StudySyncScannerController, context: Context) {}
}

final class StudySyncScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    var onError: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var hasDelivered = false
    private var configured = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        requestCamera()
    }

    private func requestCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted {
                        self.configure()
                    } else {
                        self.onError?("没有相机权限，请在系统设置中允许 Lumen 使用相机")
                    }
                }
            }
        default:
            onError?("没有相机权限，请在系统设置中允许 Lumen 使用相机")
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.startRunning()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning { session.stopRunning() }
    }

    private func configure() {
        guard !configured else { return }
        configured = true
        guard let device = AVCaptureDevice.default(for: .video) else {
            onError?("这台设备没有可用的相机")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                onError?("无法读取相机画面")
                return
            }
            session.addInput(input)

            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else {
                onError?("无法启用二维码识别")
                return
            }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]

            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.frame = view.bounds
            view.layer.addSublayer(preview)
            previewLayer = preview
        } catch {
            onError?("相机启动失败：\(error.localizedDescription)")
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !hasDelivered,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }
        hasDelivered = true
        session.stopRunning()
        onCode?(value)
    }
}
