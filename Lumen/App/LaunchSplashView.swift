import SwiftUI

/// Cold-start overlay that continues from the static launch screen, assembles
/// the Lumen mark, then opens onto the real UI. Reduce Motion keeps the same
/// mark and wordmark with a short, still transition.
struct LaunchSplashView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    @State private var ringProgress: CGFloat = 0
    @State private var markIn = false
    @State private var wordmark = false
    @State private var tagline = false
    @State private var exiting = false
    @State private var overlayOpacity = 1.0
    @State private var finished = false

    var body: some View {
        ZStack {
            splashBackground
            markStack
                .scaleEffect(exiting && !reduceMotion ? 1.08 : 1)
                .offset(y: exiting && !reduceMotion ? -18 : 0)
                .opacity(exiting ? 0 : 1)
        }
        .opacity(overlayOpacity)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lumen")
        .accessibilityAddTraits(.isHeader)
        .task { await play() }
    }

    private var splashBackground: some View {
        ZStack {
            LinearGradient(
                colors: scheme == .dark
                    ? [Color(hex: 0x3A2AC8), Color(hex: 0x1A4AD6), Color(hex: 0x0A0C11)]
                    : [Color(hex: 0x6B4AF5), Color(hex: 0x2F6BFF), Color(hex: 0xF6F7FA)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color.white.opacity(scheme == .dark ? 0.10 : 0.22), .clear],
                center: .topTrailing,
                startRadius: 12,
                endRadius: 340
            )
            LumenBackground()
                .opacity(exiting ? 1 : 0)
        }
    }

    private var markStack: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.18), lineWidth: 1.5)
                    .frame(width: 148, height: 148)
                Circle()
                    .trim(from: 0, to: reduceMotion ? 1 : ringProgress)
                    .stroke(
                        AngularGradient(
                            colors: [Color.white.opacity(0.15), Color.white, Color.white.opacity(0.2)],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                    )
                    .frame(width: 148, height: 148)
                    .rotationEffect(.degrees(-90))

                Image("LaunchMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 108, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: Color.black.opacity(0.18), radius: 16, y: 8)
                    .scaleEffect(markIn || reduceMotion ? 1 : 0.72)
                    .rotationEffect(.degrees(markIn || reduceMotion ? 0 : -12))
                    .opacity(markIn || reduceMotion ? 1 : 0)
            }

            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("Lumen")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                        .mask(alignment: .leading) {
                            Rectangle()
                                .scaleEffect(x: wordmark || reduceMotion ? 1 : 0.02, y: 1, anchor: .leading)
                        }
                    Circle()
                        .fill(Color.white)
                        .frame(width: 7, height: 7)
                        .offset(y: -2)
                        .scaleEffect(wordmark || reduceMotion ? 1 : 0.2)
                        .opacity(wordmark || reduceMotion ? 1 : 0)
                }
                Text("把大学生活收进一个屏幕")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.86))
                    .offset(y: tagline || reduceMotion ? 0 : 8)
                    .opacity(tagline || reduceMotion ? 1 : 0)
            }
        }
        .opacity(reduceMotion && !wordmark ? 0 : 1)
    }

    @MainActor
    private func play() async {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.18)) {
                markIn = true
                wordmark = true
                tagline = true
            }
            try? await Task.sleep(nanoseconds: 420_000_000)
            withAnimation(.easeInOut(duration: 0.2)) { exiting = true }
            try? await Task.sleep(nanoseconds: 220_000_000)
            await fadeOutOverlay(duration: 0.22)
            finish()
            return
        }

        withAnimation(.easeOut(duration: 0.5)) { ringProgress = 1 }
        try? await Task.sleep(nanoseconds: 60_000_000)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.78)) { markIn = true }
        try? await Task.sleep(nanoseconds: 240_000_000)
        withAnimation(.easeOut(duration: 0.32)) { wordmark = true }
        try? await Task.sleep(nanoseconds: 90_000_000)
        withAnimation(.easeOut(duration: 0.28)) { tagline = true }
        try? await Task.sleep(nanoseconds: 320_000_000)
        withAnimation(.easeInOut(duration: 0.34)) { exiting = true }
        try? await Task.sleep(nanoseconds: 340_000_000)
        await fadeOutOverlay(duration: 0.48)
        finish()
    }

    /// After the mark has left and the canvas is white, dissolve the overlay so
    /// the home screen can fade in instead of cutting in.
    @MainActor
    private func fadeOutOverlay(duration: Double) async {
        withAnimation(.easeInOut(duration: duration)) {
            overlayOpacity = 0
        }
        let nanos = UInt64((duration + 0.04) * 1_000_000_000)
        try? await Task.sleep(nanoseconds: nanos)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinished()
    }
}
