import SwiftUI
import SwiftData

struct StudySyncHomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = StudySyncStore.shared

    @State private var showScanner = false
    @State private var scannedCode: String?
    @State private var isPairingFlow = false
    @State private var showUnpairConfirm = false
    @State private var autoSyncTask: Task<Void, Never>?
    @State private var manualSyncTask: Task<Void, Never>?
    @State private var pairTask: Task<Void, Never>?
    @State private var statusTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                header
                if store.isSyncing {
                    progressCard
                }
                if let message = store.errorMessage {
                    errorCard(message)
                }
                if let pairing = store.pairing {
                    pairedContent(pairing)
                } else {
                    unpairedContent
                }
                footnote
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.md)
            .padding(.bottom, 110)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("课程同步")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showScanner, onDismiss: { handleScannerDismiss() }) {
            StudySyncScannerView { code in
                scannedCode = code
            }
        }
        .alert("解除配对？", isPresented: $showUnpairConfirm) {
            Button("解除配对", role: .destructive) {
                cancelTasks()
                store.unpair()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("解除后自动同步会停止，手机里的数据不会受影响。需要重新扫描电脑端二维码才能再次连接。")
        }
        .task {
            startAutoSync()
        }
        .onChange(of: scenePhase) { _, phase in
            handleScenePhase(phase)
        }
        .onDisappear {
            cancelTasks()
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.md) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.lumenAccent, Color.lumenMint],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text("Lumen Studybuddy")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.lumenInk)
                    Text("局域网直连 · 手机 ⇄ 电脑")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer(minLength: 0)
            }
            Text("手机和电脑在同一局域网内双向同步学期、课程、考试和作业；桌面端不连接任何云端后端，数据只在局域网内直连。")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Unpaired

    private var unpairedContent: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            SectionHeader(title: "连接步骤", subtitle: "首次使用需要电脑端配合")

            VStack(spacing: 0) {
                stepRow(
                    number: "1",
                    title: "连接同一个 Wi-Fi",
                    detail: "手机和电脑必须处在同一个局域网"
                )
                LumenHairline()
                stepRow(
                    number: "2",
                    title: "打开电脑端",
                    detail: "在 Lumen Studybuddy 进入「学期和课程 → 扫码双端同步」并显示二维码"
                )
                LumenHairline()
                stepRow(
                    number: "3",
                    title: "扫描二维码",
                    detail: "点击下方按钮，把手机对准电脑屏幕上的二维码"
                )
            }
            .lumenCard()

            Button {
                scannedCode = nil
                isPairingFlow = true
                showScanner = true
            } label: {
                Label("扫码连接电脑", systemImage: "qrcode.viewfinder")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(store.isSyncing || isPairingFlow)

            Text("需要允许 Lumen 使用相机和本地网络；如果 Windows 弹出防火墙提示，请允许 Lumen Studybuddy 访问专用网络。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stepRow(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.lumenAccent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }

    // MARK: Paired

    private func pairedContent(_ pairing: StudySyncPairing) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            connectionCard(pairing)

            if let status = store.serverStatus {
                serverStatusCard(status)
            }

            syncSummaryCard(pairing)
            actionButtons

            Text("进入本页或 App 回到前台会自动同步一次；30 秒内不会重复自动触发。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func connectionCard(_ pairing: StudySyncPairing) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(store.needsRepair ? Color.lumenCoral : Color.lumenMint)
                    .frame(width: 8, height: 8)
                Text(store.needsRepair ? "配对已失效" : "已连接电脑端")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                Spacer(minLength: 0)
                Button {
                    refreshStatus()
                } label: {
                    if store.isCheckingStatus {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("刷新状态", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenAccent)
                .disabled(store.isSyncing || store.isCheckingStatus || store.needsRepair || isPairingFlow)
                .accessibilityLabel("刷新电脑端状态")
            }

            HStack(alignment: .firstTextBaseline) {
                Text("电脑地址")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer(minLength: LumenSpacing.sm)
                Text(pairing.address)
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(Color.lumenInk)
            }

            Text("局域网直连 · 配对版本 v\(pairing.version)")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .lumenCard()
    }

    private func serverStatusCard(_ status: StudySyncStatusData) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("电脑端当前")
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                Spacer(minLength: 0)
                if let serverTime = StudySyncDates.parseISO8601(status.serverTime) {
                    Text("更新于 \(StudySyncDates.displayTime(serverTime))")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }

            if let totals = status.totals {
                totalsGrid(totals)
            }

            if let last = status.lastSync,
               let at = StudySyncDates.parseISO8601(last.at) {
                Text("电脑端上次同步：\(StudySyncDates.displayTime(at))" + (last.deviceName.map { " · \($0)" } ?? ""))
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .lumenCard()
    }

    private func syncSummaryCard(_ pairing: StudySyncPairing) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("上次同步")
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                Spacer(minLength: 0)
                if let date = pairing.lastSyncedAt {
                    Text(StudySyncDates.displayTime(date))
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                } else {
                    Text("尚未同步")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }

            if let device = pairing.lastDeviceName, !device.isEmpty {
                Text("来自 \(device)")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }

            if pairing.lastSyncedAt != nil, store.errorMessage == nil {
                Label("双端同步完成", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenMint)
            }

            if let totals = pairing.lastTotals {
                totalsGrid(totals)
            }

            if let summary = pairing.lastSummary {
                VStack(alignment: .leading, spacing: 8) {
                    Text("手机 → 电脑")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenAccent)
                    summaryRow("学期", summary.semesters)
                    summaryRow("课程", summary.courses)
                    summaryRow("考试", summary.exams)
                    summaryRow("作业", summary.assignments)
                }
                .padding(.top, 2)
            }

            if let toPhone = pairing.lastToPhone {
                VStack(alignment: .leading, spacing: 8) {
                    Text("电脑 → 手机")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenMint)
                    toPhoneRow("学期", toPhone.semesters)
                    toPhoneRow("课程", toPhone.courses)
                    toPhoneRow("考试", toPhone.exams)
                    toPhoneRow("作业", toPhone.assignments)
                }
                .padding(.top, 2)
            }

            if pairing.lastSyncedAt == nil {
                Text("完成一次同步后，这里会显示双向数据量与变更摘要。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .lumenCard()
    }

    private func totalsGrid(_ totals: StudySyncTotals) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ],
            spacing: 8
        ) {
            totalTile("学期", totals.semesters, tint: Color.lumenViolet)
            totalTile("课程", totals.courses, tint: Color.lumenAccent)
            totalTile("考试", totals.exams, tint: Color.lumenAmber)
            totalTile("作业", totals.assignments, tint: Color.lumenMint)
        }
    }

    private func totalTile(_ title: String, _ value: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.lumenInkSecondary)
            Text("\(value)")
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.08))
        )
    }

    private func summaryRow(_ title: String, _ counts: StudySyncSummaryCounts) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
            Text("新增 \(counts.added) · 更新 \(counts.updated) · 移除 \(counts.removed) · 未变 \(counts.unchanged) · 跳过 \(counts.skipped)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toPhoneRow(_ title: String, _ counts: StudySyncToPhoneCounts) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
            Spacer(minLength: 0)
            Text("更新 \(counts.updated) · 移除 \(counts.removed)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Color.lumenInkSecondary)
        }
    }

    private var actionButtons: some View {
        VStack(spacing: LumenSpacing.sm) {
            Button {
                startManualSync()
            } label: {
                HStack(spacing: 8) {
                    if store.isSyncing {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    }
                    Text(store.isSyncing ? "正在同步…" : "立即同步")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(store.isSyncing || store.isCheckingStatus || store.needsRepair || isPairingFlow)

            HStack(spacing: LumenSpacing.sm) {
                Button {
                    scannedCode = nil
                    isPairingFlow = true
                    showScanner = true
                } label: {
                    Label("重新扫码", systemImage: "qrcode.viewfinder")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenAccent)
                .disabled(store.isSyncing || store.isCheckingStatus || isPairingFlow)

                Button(role: .destructive) {
                    showUnpairConfirm = true
                } label: {
                    Label("解除配对", systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenCoral)
                .disabled(store.isSyncing || store.isCheckingStatus || isPairingFlow)
            }
        }
    }

    // MARK: Status / Error cards

    private var progressCard: some View {
        HStack(spacing: LumenSpacing.sm) {
            ProgressView()
            Text(store.progressMessage ?? "正在同步…")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
            Spacer(minLength: 0)
        }
        .lumenCard(padding: 14)
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.lumenCoral)
            Text(message)
                .font(.footnote)
                .foregroundStyle(Color.lumenCoral)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.lumenCoralSoft)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.lumenCoral.opacity(0.18), lineWidth: 0.5)
        )
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("局域网直连，不经过云端", systemImage: "wifi")
            Label("手机与电脑的修改会双向合并", systemImage: "arrow.left.arrow.right")
            Label("学期、课程、考试、作业、闪卡、题库、错题与 LumenVocab 一并同步", systemImage: "square.stack.3d.up")
        }
        .font(.caption2)
        .foregroundStyle(Color.lumenInkTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Lifecycle

    private func startAutoSync() {
        guard store.pairing != nil, !store.needsRepair, !showScanner, !isPairingFlow else { return }
        autoSyncTask?.cancel()
        autoSyncTask = Task {
            await store.autoSyncIfNeeded(context: context)
        }
    }

    private func startManualSync() {
        guard !store.isSyncing, !store.isCheckingStatus, !isPairingFlow else { return }
        manualSyncTask?.cancel()
        manualSyncTask = Task {
            await store.syncNow(context: context, manual: true)
        }
    }

    private func refreshStatus() {
        guard !store.isSyncing, !store.isCheckingStatus, !isPairingFlow else { return }
        statusTask?.cancel()
        statusTask = Task {
            await store.refreshStatus()
        }
    }

    private func handleScannerDismiss() {
        guard let code = scannedCode else {
            isPairingFlow = false
            return
        }
        scannedCode = nil
        isPairingFlow = true
        pairTask?.cancel()
        pairTask = Task {
            await store.pair(rawQR: code, context: context)
            isPairingFlow = false
        }
    }

    private func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            startAutoSync()
        case .inactive, .background:
            autoSyncTask?.cancel()
            autoSyncTask = nil
        @unknown default:
            break
        }
    }

    private func cancelTasks() {
        autoSyncTask?.cancel()
        autoSyncTask = nil
        manualSyncTask?.cancel()
        manualSyncTask = nil
        pairTask?.cancel()
        pairTask = nil
        statusTask?.cancel()
        statusTask = nil
        isPairingFlow = false
    }
}
