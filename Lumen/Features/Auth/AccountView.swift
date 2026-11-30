import SwiftUI

/// Signed-in profile. Reached from the avatar in the Home header; signing out
/// returns the app to the launch login screen.
struct AccountView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss

    @State private var showSignOutConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if let session = auth.session {
                    profileHeader(session)
                    detailsCard(session)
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
        .navigationTitle("账号")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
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

    private func profileHeader(_ session: AuthSession) -> some View {
        VStack(spacing: LumenSpacing.sm) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.lumenAccent, Color.lumenViolet],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 76, height: 76)
                Text(String((session.displayName ?? (session.phone.isEmpty ? "Lumen" : session.phone)).prefix(1)))
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
            }

            Text(session.displayName ?? "Lumen 用户")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.lumenInk)

            Text(session.isNewUser ? "新账号已创建" : "已登录")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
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

    private func detailsCard(_ session: AuthSession) -> some View {
        VStack(spacing: 0) {
            DetailRow(label: "手机号", value: session.phone.isEmpty ? "未绑定" : session.maskedPhone, systemImage: "iphone")
                .padding(.vertical, LumenSpacing.md)
            LumenHairline()
            DetailRow(label: "登录方式", value: session.provider.label, systemImage: "key")
                .padding(.vertical, LumenSpacing.md)
            LumenHairline()
            DetailRow(
                label: "注册时间",
                value: session.createdAt.formatted(date: .abbreviated, time: .shortened),
                systemImage: "calendar"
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
}
