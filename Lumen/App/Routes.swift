import Foundation
import SwiftUI
import UIKit

// MARK: - Routes
//
// One enum per tab stack. Values are Hashable so `NavigationStack` can own the
// path and restore it across launches.

enum Route: Hashable {
    // Value screens
    case assignmentList
    case examList
    case gradebook
    case noticeList
    case agendaList

    // Forms
    case assignmentForm
    case examForm
    case scheduleForm
    case noticeForm
    case tripForm
    case tripList
    case tripDetail(String)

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
    case ocrImport
    case timetableImport

    // Settings
    case notificationSettings
    case vacationSettings
    case vacationAssignments
    case vacationPlans
    case watchSettings
    case privacySettings
    case readingSettings
    case developerPreview
    case aboutLumen
    case sdkList
    case privacyPolicy
    case userAgreement
    case cloudData

    // Study tools
    case gpaCalculator
    case ledger
    case focusSetup
    case focusSettings
    case focusSummary(String)
    case pomodoro
    case cinelife
    case magicCards
    case magicCardSearch
    case vocabHome
    case questionBank
    case quizHistory
    case quizRecord(String)
    case questionFolder(String, String, String, String, String)
    case calorieHome
    case studySync
    case skillAssistant
    case skillDetail(SkillItem)
    case deskpad

    // Account
    case account
    case accountSecurity
}

enum AppTab: Int, Hashable, CaseIterable {
    case home
    case timeline
    case studybuddy
    case tools
    case settings

    var title: LocalizedStringKey {
        switch self {
        case .home: return "首页"
        case .timeline: return "时间线"
        case .studybuddy: return "Studybuddy"
        case .tools: return "工具箱"
        case .settings: return "设置"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .timeline: return "calendar.day.timeline.left"
        case .studybuddy: return "graduationcap.fill"
        case .tools: return "books.vertical"
        case .settings: return "gearshape"
        }
    }
}

// MARK: - Navigation state

/// Owns the selected tab and one navigation path per tab. Living in the
/// environment lets a screen deep inside one tab jump to another tab — what
/// tapping the "next class" card on Home must do, matching the Android build's
/// `navigateMain(ROUTE_TIMELINE)`.
@Observable
final class AppNavigation {
    var tab: AppTab = .home
    var homePath: [Route] = []
    var timelinePath: [Route] = []
    var studybuddyPath: [Route] = []
    var toolsPath: [Route] = []
    var settingsPath: [Route] = []
}

// MARK: - Toast

@Observable
final class ToastCenter {
    var message: String?
    private var dismissTask: Task<Void, Never>?

    @MainActor
    func show(_ text: String) {
        dismissTask?.cancel()
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) {
            message = text
        }
        dismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeOut(duration: 0.25)) {
                message = nil
            }
        }
    }
}
