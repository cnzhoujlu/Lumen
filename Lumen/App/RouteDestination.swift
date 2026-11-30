import SwiftUI

/// Maps a `Route` to a screen. Kept in one switch so every push destination is
/// visible at a glance.
struct RouteDestination: View {
    let route: Route

    var body: some View {
        switch route {
        case .assignmentList:
            AssignmentListView()
        case .examList:
            ExamListView()
        case .noticeList:
            NoticeListView()
        case .agendaList:
            AgendaListView()
        case .assignmentForm:
            AssignmentFormView()
        case .examForm:
            ExamFormView()
        case .scheduleForm:
            ScheduleFormView()
        case .noticeForm:
            NoticeFormView()
        case .courseSettings:
            CourseSettingsView()
        case .periodEditor:
            PeriodEditorView()
        case .courseForm(let id):
            CourseFormView(courseID: id)
        case .mistakeBook:
            MistakeBookView()
        case .mistakeEditor:
            MistakeEditorView()
        case .mistakeDetail(let id):
            MistakeDetailView(mistakeID: id)
        case .mistakePaper:
            MistakePaperView()
        case .resourceLibrary:
            ResourceLibraryView()
        case .resourceDetail(let id):
            ResourceDetailView(resourceID: id)
        case .ocrImport:
            ScreenshotImportView()
        case .notificationSettings:
            NotificationSettingsView()
        case .developerPreview:
            DeveloperPreviewView()
        case .account:
            AccountView()
        }
    }
}
