import Foundation
import SwiftUI

// MARK: - Routes
//
// One enum per tab stack. Values are Hashable so `NavigationStack` can own the
// path and restore it across launches.

enum Route: Hashable {
    // Value screens
    case assignmentList
    case examList
    case noticeList

    // Forms
    case assignmentForm
    case examForm
    case scheduleForm
    case noticeForm

    // Courses
    case courseSettings
    case periodEditor
    case courseForm(String?)

    // Tools
    case mistakeBook
    case mistakeEditor
    case mistakeDetail(String)
    case mistakePaper
    case resourceLibrary
    case resourceDetail(String)
    case xuexitong

    // Settings
    case notificationSettings
    case developerPreview
}

enum AppTab: Int, Hashable, CaseIterable {
    case home
    case timeline
    case tools
    case settings

    var title: String {
        switch self {
        case .home: return "首页"
        case .timeline: return "时间线"
        case .tools: return "资料库"
        case .settings: return "设置"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .timeline: return "calendar.day.timeline.left"
        case .tools: return "books.vertical"
        case .settings: return "gearshape"
        }
    }
}

// MARK: - Toast

@Observable
final class ToastCenter {
    var message: String?
    private var dismissTask: Task<Void, Never>?

    @MainActor
    func show(_ text: String) {
        dismissTask?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            message = text
        }
        dismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                message = nil
            }
        }
    }
}
