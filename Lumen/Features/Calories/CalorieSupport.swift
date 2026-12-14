import Foundation
import SwiftUI
import UIKit

extension UIImage {
    /// Normalises orientation and bounds the long edge so Vision and local
    /// storage stay fast without losing nutrition-label legibility.
    func calorieNormalized(maxDimension: CGFloat = 2200) -> UIImage {
        let maxSide = max(size.width, size.height)
        guard maxSide > 0 else { return self }
        let scale = min(1, maxDimension / maxSide)
        let target = CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

enum CalorieDates {
    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEE"
        return formatter
    }()

    private static let shortFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter
    }()

    static func dayLabel(_ date: Date, now: Date = .now) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return "今天" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "昨天"
        }
        return dayFormatter.string(from: date)
    }

    static func shortDay(_ date: Date) -> String {
        shortFormatter.string(from: date)
    }

    static func monthLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy 年 M 月"
        return formatter.string(from: date)
    }

    static func customRangeLabel(start: Date, end: Date) -> String {
        let startOfStart = Calendar.current.startOfDay(for: start)
        let startOfEnd = Calendar.current.startOfDay(for: end)
        if startOfStart == startOfEnd {
            return shortFormatter.string(from: start)
        }
        return "\(shortFormatter.string(from: start)) – \(shortFormatter.string(from: end))"
    }

    static func startOfDay(_ date: Date) -> Date {
        Calendar.current.startOfDay(for: date)
    }

    static func endOfDay(_ date: Date) -> Date {
        let start = Calendar.current.startOfDay(for: date)
        return Calendar.current.date(byAdding: .day, value: 1, to: start)?.addingTimeInterval(-1) ?? date
    }
}

struct CalorieRing: View {
    let progress: Double
    let tint: Color
    var lineWidth: CGFloat = 10

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.lumenHairline, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.55, dampingFraction: 0.86), value: progress)
        }
    }
}

struct CaloriePhotoThumbnail: View {
    let fileNames: [String]
    var size: CGFloat = 56
    var cornerRadius: CGFloat = 14

    var body: some View {
        Group {
            if let name = fileNames.first,
               let image = UIImage(contentsOfFile: LumenFiles.caloriePhotoURL(name).path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.lumenSurfaceAlt
                    Image(systemName: "fork.knife")
                        .font(.system(size: size * 0.32, weight: .semibold))
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }
}

enum CalorieSummary {
    static func total(_ entries: [CalorieEntry]) -> Double {
        entries.reduce(0) { $0 + $1.totalKcal }
    }

    static func todayEntries(_ entries: [CalorieEntry], now: Date = .now) -> [CalorieEntry] {
        entries.filter { Calendar.current.isDate($0.eatenAt, inSameDayAs: now) }
    }

    static func monthEntries(_ entries: [CalorieEntry], now: Date = .now) -> [CalorieEntry] {
        entries.filter { Calendar.current.isDate($0.eatenAt, equalTo: now, toGranularity: .month) }
    }

    static func entries(_ entries: [CalorieEntry], from start: Date, to end: Date) -> [CalorieEntry] {
        let lower = CalorieDates.startOfDay(start)
        let upper = CalorieDates.endOfDay(end)
        return entries.filter { $0.eatenAt >= lower && $0.eatenAt <= upper }
    }
}
