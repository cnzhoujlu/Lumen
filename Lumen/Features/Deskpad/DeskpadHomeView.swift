import SwiftUI
import UIKit

struct DeskpadHomeView: View {
    @StateObject private var client = DeskpadClient()
    @AppStorage("lumen.deskpad.pairing") private var savedPairing = ""
    @State private var showScanner = false
    @State private var showConsole = false
    @State private var errorMessage: String?
    @State private var connecting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                hero
                if client.status.isConnected {
                    connectedCard
                } else {
                    connectCard
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                        .padding(.horizontal, 4)
                }
                howItWorks
                featureGrid
                Text("Deskpad 只在同一局域网内工作，配对令牌不会上传云端。电脑端应用为 Lumen Deskpad Connect。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .padding(.top, 4)
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.sm)
            .padding(.bottom, 120)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("Deskpad")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showScanner) {
            DeskpadScannerView { code in
                handleScannedCode(code)
            }
            .presentationDetents([.large])
        }
        .fullScreenCover(isPresented: $showConsole) {
            DeskpadConsoleView(client: client)
        }
        .onAppear(perform: reconnectIfPossible)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [Color.lumenViolet, Color.lumenAccent], startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                Spacer()
                Text("LOCAL")
                    .font(.caption2.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(Color.lumenMint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.lumenMint.opacity(0.12)))
            }
            Text("Deskpad")
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.lumenInk)
            Text("把 iPhone 或 iPad 变成这台电脑的横屏控制台。")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
            Text("音量、播放、快捷键、剪切板和快速打开，在同一个局域网里触手可及。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(LumenSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.lumenViolet.opacity(0.17), Color.lumenAccent.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenViolet.opacity(0.2), lineWidth: 0.5)
        )
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("连接电脑")
                        .font(.headline)
                    Text("在电脑上打开 Lumen Deskpad Connect，扫描它显示的二维码。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 24))
                    .foregroundStyle(Color.lumenAccent)
            }
            Button {
                errorMessage = nil
                showScanner = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "camera.viewfinder")
                    Text("扫描电脑二维码")
                    Spacer()
                    if connecting { ProgressView().tint(.white) }
                    else { Image(systemName: "arrow.right") }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [Color.lumenViolet, Color.lumenAccent], startPoint: .leading, endPoint: .trailing))
                )
            }
            .buttonStyle(DeskpadPressStyle())
            .disabled(connecting)

            if let saved = DeskpadPairing.parse(savedPairing), !savedPairing.isEmpty {
                Button {
                    connect(saved)
                } label: {
                    Label("重新连接 \(saved.displayHost)", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenAccent)
                }
                .buttonStyle(.plain)
            }
        }
        .lumenCard()
    }

    private var connectedCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(client.serverName)
                        .font(.headline)
                    Text(client.pairing?.displayHost ?? "")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(Color.lumenMint).frame(width: 6, height: 6)
                    Text(client.latency.map { "\($0) ms" } ?? "已连接")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenMint)
                }
            }
            Button {
                showConsole = true
            } label: {
                Label("进入控制台", systemImage: "rectangle.inset.filled")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 46)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
        }
        .lumenCard()
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("三步开始")
                .font(.headline)
            step(1, "在 Windows 电脑上打开 Lumen Deskpad Connect")
            step(2, "手机和电脑连接同一个 Wi-Fi")
            step(3, "扫描二维码，进入横屏控制台")
        }
        .lumenCard()
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 10) {
            Text("\(number)")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.lumenAccentSoft))
            Text(text)
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
    }

    private var featureGrid: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("控制台模块")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: LumenSpacing.sm) {
                ForEach(DeskpadModule.allCases.filter { $0 != .connection && $0 != .empty }) { module in
                    HStack(spacing: 10) {
                        Image(systemName: module.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(module.tint)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(module.tint.opacity(0.12)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(module.title).font(.caption.weight(.semibold)).foregroundStyle(Color.lumenInk)
                            Text(module.subtitle).font(.caption2).foregroundStyle(Color.lumenInkTertiary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.lumenSurface))
                }
            }
        }
    }

    private func handleScannedCode(_ code: String) {
        guard let pairing = DeskpadPairing.parse(code) else {
            errorMessage = "二维码不是 Lumen Deskpad 的配对码"
            return
        }
        guard pairing.version == 1 else {
            errorMessage = "电脑端协议版本不兼容，请更新 Lumen Deskpad Connect"
            return
        }
        connect(pairing)
    }

    private func connect(_ pairing: DeskpadPairing) {
        connecting = true
        errorMessage = nil
        Task {
            await client.connect(pairing)
            connecting = false
            if client.status.isConnected {
                savedPairing = "lumen-deskpad://pair?host=\(pairing.host)&port=\(pairing.port)&token=\(pairing.token)&v=\(pairing.version)"
                showConsole = true
            } else {
                if case .failed(let message) = client.status { errorMessage = message }
            }
        }
    }

    private func reconnectIfPossible() {
        guard !client.status.isConnected,
              let saved = DeskpadPairing.parse(savedPairing) else { return }
        // Do not auto-connect with an expired token; leave a visible retry button.
        _ = saved
    }
}

/// A soft, springy press response used by the console and scanner controls.
struct DeskpadPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
