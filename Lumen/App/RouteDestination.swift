import SwiftUI

/// Maps a `Route` to a screen. Kept in one switch so every push destination is
/// visible at a glance.
struct RouteDestination: View {
    let route: Route

    var body: some View {
        Group {
            switch route {
        case .assignmentList:
            AssignmentListView()
        case .examList:
            ExamListView()
        case .gradebook:
            GradebookView()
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
        case .tripForm:
            TripPremiumGate { TripEditorView() }
        case .tripList:
            TripPremiumGate { TripListView() }
        case .tripDetail(let id):
            TripPremiumGate { TripDetailView(tripID: id) }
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
        case .timetableImport:
            TimetableImportView()
        case .notificationSettings:
            NotificationSettingsView()
        case .vacationSettings:
            VacationSettingsView()
        case .vacationAssignments:
            VacationAssignmentsView()
        case .vacationPlans:
            VacationPlansView()
        case .watchSettings:
            WatchSettingsView()
        case .privacySettings:
            PrivacySettingsView()
        case .readingSettings:
            ReadingSettingsView()
        case .developerPreview:
            DeveloperPreviewView()
        case .aboutLumen:
            AboutLumenView()
        case .sdkList:
            SDKListView()
        case .privacyPolicy:
            LegalDocumentView(kind: .privacy)
        case .userAgreement:
            LegalDocumentView(kind: .agreement)
        case .cloudData:
            CloudDataView()
        case .gpaCalculator:
            GPACalculatorView()
        case .ledger:
            LedgerView()
        case .focusSetup:
            FocusSetupView()
        case .focusSettings:
            FocusSettingsView()
        case .pomodoro:
            PomodoroView()
        case .cinelife:
            CinelifeView()
        case .magicCards:
            StudybuddyLoadGate(kind: .magicCards) { MagicCardsView() }
        case .magicCardSearch:
            StudybuddyLoadGate(kind: .magicCards) { MagicCardSearchScreen() }
        case .vocabHome:
            StudybuddyLoadGate(kind: .vocabHome) { VocabHomeView() }
        case .questionBank:
            StudybuddyLoadGate(kind: .questionBank) { QuestionBankHomeView() }
        case .quizHistory:
            StudybuddyLoadGate(kind: .quizHistory) { QuizHistoryView() }
        case .quizRecord(let id):
            StudybuddyLoadGate(kind: .quizRecord) { QuizRecordDetailView(recordID: id) }
        case .questionFolder(let courseName, let displayName, let source, let folderID, let colorKey):
            StudybuddyLoadGate(kind: .questionTree) {
                QuestionBankFolderView(
                    courseName: courseName,
                    courseDisplayName: displayName,
                    source: source,
                    folderID: folderID,
                    colorKey: colorKey
                )
            }
        case .calorieHome:
            CalorieHomeView()
        case .studySync:
            StudySyncHomeView()
        case .deskpad:
            DeskpadHomeView()
        case .skillAssistant:
            SkillAssistantView()
        case .skillDetail(let skill):
            SkillDetailView(skill: skill)
        case .focusSummary(let id):
            FocusSummaryView(sessionID: id)
        case .accountSecurity:
            AccountSecurityView()
        case .account:
            AccountView()
        }
        }
        .lumenAdaptivePage(maxWidth: 1100)
    }
}
