import SwiftUI
import SwiftData
import Combine
import Foundation
import UIKit

struct TripCoverThumbnail: View {
    let trip: Trip
    var size: CGFloat = 64
    var cornerRadius: CGFloat = 14

    private var image: UIImage? {
        guard !trip.coverFileName.isEmpty else { return nil }
        return UIImage(contentsOfFile: LumenFiles.tripCoverURL(trip.coverFileName).path)
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [
                            trip.accentHex.isEmpty ? Color.lumenViolet : Color(hex: trip.accentHex),
                            Color.lumenAccent
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "airplane.departure")
                        .font(.system(size: size * 0.34, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
        .accessibilityHidden(true)
    }
}

struct TripHomeRow: View {
    let trip: Trip
    let now: Date
    var overlapsVacation: Bool = false

    private var status: TripStatus { trip.status(now: now) }

    private var isReturnDay: Bool {
        status == .active && Calendar.current.isDate(trip.endDate, inSameDayAs: now)
    }

    private var statusColor: Color {
        switch status {
        case .upcoming: return Color.lumenAccent
        case .active: return Color.lumenMint
        case .completed: return Color.lumenInkTertiary
        }
    }

    private var subtitle: String {
        if trip.destinationName.isEmpty {
            return trip.dateRangeLabel
        }
        return "\(trip.destinationName) · \(trip.dateRangeLabel)"
    }

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            TripCoverThumbnail(trip: trip, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(trip.title.isEmpty ? "未命名旅程" : trip.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(1)
                    if status == .active {
                        HStack(spacing: 3) {
                            Circle().fill(Color.lumenMint).frame(width: 5, height: 5)
                            Text("旅程中")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.lumenMint)
                        }
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(1)
                if overlapsVacation || isReturnDay {
                    HStack(spacing: 8) {
                        if overlapsVacation {
                            Label("假期旅程", systemImage: "sun.max")
                                .foregroundStyle(Color.lumenAmber)
                        }
                        if isReturnDay {
                            Label("返程日", systemImage: "airplane.arrival")
                                .foregroundStyle(Color.lumenCoral)
                        }
                    }
                    .font(.caption2.weight(.semibold))
                }
                HStack(spacing: 6) {
                    Text(trip.countdownText(now: now))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(statusColor)
                        .monospacedDigit()
                    Text("· \(trip.events.count) 项安排")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct TripListView: View {
    @Query(sort: \Trip.startDate) private var trips: [Trip]
    @State private var now = Date()

    private var activeAndUpcoming: [Trip] {
        trips.filter { $0.status(now: now) != .completed }
            .sorted { lhs, rhs in
                let lhsPriority = lhs.status(now: now) == .active ? 0 : 1
                let rhsPriority = rhs.status(now: now) == .active ? 0 : 1
                if lhsPriority != rhsPriority { return lhsPriority < rhsPriority }
                return lhs.startDate < rhs.startDate
            }
    }

    private var completed: [Trip] {
        trips.filter { $0.status(now: now) == .completed }
            .sorted { $0.endDate > $1.endDate }
    }

    var body: some View {
        TripPremiumGate {
            listContent
        }
    }

    private var listContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.xl) {
                if activeAndUpcoming.isEmpty, completed.isEmpty {
                    LumenEmptyState(
                        title: "还没有旅程",
                        message: "创建一段旅程，把交通、住宿、餐饮、活动和清单集中规划。旅程日程也会进入时间线与主页今日安排。",
                        systemImage: "airplane.departure",
                        actionTitle: "新建旅程",
                        action: {
                            guard TripAccess.require() else { return }
                            showNewTrip = true
                        }
                    )
                    .lumenCard()
                }

                if !activeAndUpcoming.isEmpty {
                    tripSection(title: "即将出发与进行中", items: activeAndUpcoming)
                }

                if !completed.isEmpty {
                    tripSection(title: "已结束", items: completed)
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 140)
        }
        .background(LumenBackground())
        .navigationTitle("旅程")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard TripAccess.require() else { return }
                    showNewTrip = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建旅程")
            }
        }
        .sheet(isPresented: $showNewTrip) {
            NavigationStack {
                TripEditorView()
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
    }

    @State private var showNewTrip = false

    private func tripSection(title: String, items: [Trip]) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "\(title) · \(items.count)")
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, trip in
                    TripGatedLink(destination: Route.tripDetail(trip.id)) {
                        TripHomeRow(trip: trip, now: now)
                    }
                    .buttonStyle(LumenPressStyle())
                    if index < items.count - 1 {
                        LumenHairline(leading: 76)
                    }
                }
            }
            .lumenCard(padding: LumenSpacing.md)
        }
    }
}
