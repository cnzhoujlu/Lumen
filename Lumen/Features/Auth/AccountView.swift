import SwiftUI
import SwiftData

// MARK: - Account / profile

struct AccountView: View {
    @Environment(AuthStore.self) private var auth
    @EnvironmentObject private var entitlements: EntitlementStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query private var courses: [Course]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query private var schedules: [ScheduleItem]
    @Query private var semesters: [Semester]
    @Query private var periods: [PeriodSlot]

    @State private var profile: CloudSyncService.LumenProfile?
    @State private var devices: [CloudSyncService.LumenDevice] = []
    @State private var showEdit = false
    @State private var isSyncing = false
    @State private var showSignOutConfirm = false
    @State private var didLoad = false

    private var session: AuthSession? { auth.session }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if let session {
                    header(session)
                    detailsCard(session)
                    statsCard
                    devicesSection
                    cloudDataSection(session)
                    comingSoon
                    signOutButton
                } else {
                    LumenEmptyState(
                        title: "还没有登录",
                        message: "返回首页，点击右上角头像即可登录。",
                        systemImage: "person.crop.circle.badge.questionmark"
                    )
                    .lumenCard()
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 120)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("我的")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task {
            guard !didLoad else { return }
            didLoad = true
            await load()
        }
        .sheet(isPresented: $showEdit) {
            ProfileEditView(profile: profile, userID: session?.userID ?? "")
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("退出登录？", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) {
                auth.signOut()
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后本地数据仍会保留，重新登录即可继续使用。")
        }
    }

    // MARK: Header

    private func header(_ session: AuthSession) -> some View {
        VStack(spacing: LumenSpacing.md) {
            AvatarView(key: profile?.avatarKey ?? "avatar-1", size: 84)

            Text(profile?.username ?? session.displayName ?? "Lumen 用户")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.lumenInk)

            Button {
                PaywallCenter.shared.present(.accountUpgrade)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: entitlements.isUnlimited ? "crown.fill" : "person.crop.circle")
                        .font(.caption2)
                    Text(entitlements.badgeTitle)
                        .font(.caption2.weight(.bold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(
                        entitlements.isUnlimited
                            ? Color.lumenAmber.opacity(0.16)
                            : Color.lumenAccentSoft
                    )
                )
                .foregroundStyle(entitlements.isUnlimited ? Color.lumenAmber : Color.lumenAccent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("当前版本 \(entitlements.badgeTitle)")

            Text(session.loginMethod ?? "未知")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)

            Button {
                showEdit = true
            } label: {
                Label("编辑资料", systemImage: "pencil")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .tint(Color.lumenAccent)
            .accessibilityIdentifier("account.edit")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, LumenSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }

    // MARK: Details

    private func detailsCard(_ session: AuthSession) -> some View {
        VStack(spacing: 0) {
            DetailRow(label: "登录方式", value: session.loginMethod ?? "未知", systemImage: "key")
                .padding(.vertical, LumenSpacing.md)
            LumenHairline()
            DetailRow(
                label: "手机号",
                value: session.phone.isEmpty ? "未绑定" : session.maskedPhone,
                systemImage: "iphone"
            )
            .padding(.vertical, LumenSpacing.md)
            LumenHairline()
            DetailRow(label: "账号 ID", value: session.userID, systemImage: "number")
                .padding(.vertical, LumenSpacing.md)
        }
        .padding(.horizontal, LumenSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }

    // MARK: Stats

    private var statsCard: some View {
        NavigationLink {
            StudyStatsView()
        } label: {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                HStack {
                    Label("学习统计", systemImage: "chart.xyaxis.line")
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }

                HStack(spacing: LumenSpacing.lg) {
                    statNumber("\(assignments.count)", "作业")
                    statNumber("\(assignments.filter(\.done).count)", "已完成")
                    statNumber("\(exams.count)", "考试")
                    statNumber("\(exams.filter(\.done).count)", "完成考试")
                }

                GeometryReader { geometry in
                    let total = max(assignments.count, 1)
                    let ratio = CGFloat(assignments.filter(\.done).count) / CGFloat(total)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.lumenHairline)
                        Capsule()
                            .fill(LinearGradient(colors: [Color.lumenMint, Color.lumenAccent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geometry.size.width * ratio)
                    }
                }
                .frame(height: 8)

                Text("查看完成趋势、课程分布、任务热力与成就")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            .lumenCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("account.stats")
    }

    private func statNumber(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(Color.lumenInk)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Devices

    private var devicesSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Text("已登录设备")
                    .font(.headline)
                Spacer()
                Text("\(devices.count)/3")
                    .font(.caption)
                    .foregroundStyle(devices.count >= 3 ? Color.lumenCoral : Color.lumenInkSecondary)
            }

            if devices.isEmpty {
                Text("设备列表需要联网获取；下拉重试或点击下方立即同步。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            } else {
                ForEach(devices) { device in
                    HStack(spacing: LumenSpacing.md) {
                        Image(systemName: device.isCurrent ? "iphone.gen3" : "ipad.and.iphone")
                            .foregroundStyle(Color.lumenAccent)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("设备 \(device.deviceID.prefix(8))")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.lumenInk)
                                if device.isCurrent {
                                    Text("当前")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.lumenAccentSoft))
                                        .foregroundStyle(Color.lumenAccent)
                                }
                            }
                            Text("\(providerLabel(device.provider)) · \(LumenText.relativeTime(since: device.lastSeenAt))")
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }

                        Spacer(minLength: 0)

                        if !device.isCurrent {
                            Button(role: .destructive) {
                                removeDevice(device.deviceID)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.footnote)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                    if device.deviceID != devices.last?.deviceID {
                        LumenHairline()
                    }
                }
            }
        }
        .lumenCard()
    }

    // MARK: Cloud data

    private func cloudDataSection(_ session: AuthSession) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("云端同步数据")
                .font(.headline)

            VStack(spacing: 0) {
                countRow("课程", courses.count)
                LumenHairline()
                countRow("作业", assignments.count)
                LumenHairline()
                countRow("考试", exams.count)
                LumenHairline()
                countRow("通知", notices.count)
                LumenHairline()
                countRow("日程", schedules.count)
                LumenHairline()
                countRow("学期 / 节次", (semesters.isEmpty ? 0 : 1) + periods.count)
            }

            Button {
                syncNow(session)
            } label: {
                HStack {
                    Label("立即同步", systemImage: "arrow.triangle.2.circlepath")
                    Spacer()
                    if isSyncing { ProgressView() }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(isSyncing)
            .accessibilityIdentifier("account.sync")

            if let last = lastSyncDate(session) {
                Text("上次同步：\(LumenText.relativeTime(since: last))")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard()
    }

    private func countRow(_ title: String, _ count: Int) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInk)
            Spacer()
            Text("\(count)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .padding(.vertical, 8)
    }

    private var comingSoon: some View {
        HStack(spacing: LumenSpacing.md) {
            Image(systemName: "sparkles")
                .foregroundStyle(Color.lumenViolet)
            Text("更多账号功能正在开发中")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private var signOutButton: some View {
        Button(role: .destructive) {
            showSignOutConfirm = true
        } label: {
            Text("退出登录")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.bordered)
        .tint(Color.lumenCoral)
        .accessibilityIdentifier("account.signout")
    }

    // MARK: Actions

    private func load() async {
        guard let session else { return }
        profile = await CloudSyncService.shared.loadProfile(userID: session.userID)
        devices = await CloudSyncService.shared.devices()

        if profile == nil {
            profile = CloudSyncService.LumenProfile(
                username: session.displayName ?? "Lumen 用户",
                avatarKey: "avatar-1",
                updatedAt: .now
            )
            let key = "lumen.profile.setup.\(session.userID)"
            if !UserDefaults.standard.bool(forKey: key) {
                UserDefaults.standard.set(true, forKey: key)
                showEdit = true
            }
        }
    }

    private func syncNow(_ session: AuthSession) {
        isSyncing = true
        Task {
            await CloudSyncService.shared.sync(
                context: context,
                userID: session.userID,
                provider: session.provider.rawValue
            )
            isSyncing = false
            UserDefaults.standard.set(Date.now, forKey: "lumen.lastSync.\(session.userID)")
            await load()
            if let error = CloudSyncService.shared.lastError {
                toast.show(error)
            } else {
                toast.show("同步完成")
            }
        }
    }

    private func removeDevice(_ id: String) {
        Task {
            do {
                try await CloudSyncService.shared.removeDevice(id)
                devices = await CloudSyncService.shared.devices()
                toast.show("设备已移除")
            } catch {
                toast.show((error as? LocalizedError)?.errorDescription ?? "移除失败")
            }
        }
    }

    private func lastSyncDate(_ session: AuthSession) -> Date? {
        UserDefaults.standard.object(forKey: "lumen.lastSync.\(session.userID)") as? Date
    }

    private func providerLabel(_ raw: String) -> String {
        switch raw.lowercased() {
        case "apple": return "Apple"
        case "phone": return "手机号"
        case "username": return "账号密码"
        default: return raw.isEmpty ? "未知" : raw
        }
    }
}

// MARK: - Edit profile

private struct ProfileEditView: View {
    let profile: CloudSyncService.LumenProfile?
    let userID: String

    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @State private var username = ""
    @State private var avatarKey = "avatar-1"
    @State private var errorMessage: String?
    @State private var saving = false

    init(profile: CloudSyncService.LumenProfile?, userID: String) {
        self.profile = profile
        self.userID = userID
        _username = State(initialValue: profile?.username ?? "")
        _avatarKey = State(initialValue: profile?.avatarKey ?? "avatar-1")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("用户名", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("profile.username")
                } header: {
                    Text("用户名")
                } footer: {
                    Text("2–20 个字符，支持中文、字母、数字和下划线。服务端会做敏感词与保留名检查。")
                }

                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: LumenSpacing.md)], spacing: LumenSpacing.md) {
                        ForEach(AvatarCatalog.items) { item in
                            Button {
                                avatarKey = item.id
                            } label: {
                                AvatarView(key: item.id, size: 58)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.lumenAccent, lineWidth: 2.5)
                                            .opacity(avatarKey == item.id ? 1 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item.title)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("头像（仅内置头像）")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                }

                Section {
                    Button {
                        save()
                    } label: {
                        HStack {
                            if saving { ProgressView() }
                            Text("保存")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(saving)
                    .accessibilityIdentifier("profile.save")
                }
            }
            .navigationTitle("编辑资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onChange(of: auth.isSignedIn) { _, signedIn in
                if !signedIn { dismiss() }
            }
        }
    }

    private func save() {
        let clean = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if let basic = UsernamePolicy.basicError(clean) {
            errorMessage = basic
            return
        }

        saving = true
        errorMessage = nil
        Task {
            if let serverError = await CloudSyncService.shared.validateUsername(clean) {
                errorMessage = serverError
                saving = false
                return
            }

            do {
                try await CloudSyncService.shared.saveProfile(
                    CloudSyncService.LumenProfile(
                        username: clean,
                        avatarKey: avatarKey,
                        updatedAt: .now
                    ),
                    userID: userID
                )
                auth.updateDisplayName(clean)
                saving = false
                toast.show("资料已保存")
                dismiss()
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "保存失败，请稍后重试"
                saving = false
            }
        }
    }
}
