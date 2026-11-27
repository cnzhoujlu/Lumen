package com.example.lumen.ui

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.example.lumen.data.model.LumenData
import com.example.lumen.notifications.NotificationScheduler
import com.example.lumen.ui.components.AddItemSheet
import com.example.lumen.ui.components.AddTarget
import com.example.lumen.ui.components.FloatingPillNavigation
import com.example.lumen.ui.courses.CourseFormScreen
import com.example.lumen.ui.courses.CourseSettingsScreen
import com.example.lumen.ui.courses.PeriodEditorScreen
import com.example.lumen.ui.developer.DeveloperPasswordScreen
import com.example.lumen.ui.developer.DeveloperPreviewPanelScreen
import com.example.lumen.ui.forms.AssignmentFormScreen
import com.example.lumen.ui.forms.ExamFormScreen
import com.example.lumen.ui.forms.NoticeFormScreen
import com.example.lumen.ui.forms.ScheduleFormScreen
import com.example.lumen.ui.home.HomeScreen
import com.example.lumen.ui.lists.AssignmentListScreen
import com.example.lumen.ui.lists.ExamListScreen
import com.example.lumen.ui.lists.NoticeListScreen
import com.example.lumen.ui.mistakes.MistakeBookScreen
import com.example.lumen.ui.mistakes.MistakeDetailScreen
import com.example.lumen.ui.mistakes.MistakeEditorScreen
import com.example.lumen.ui.mistakes.MistakePaperScreen
import com.example.lumen.ui.ocr.AssignmentOcrImportScreen
import com.example.lumen.ui.resources.ResourceDetailScreen
import com.example.lumen.ui.resources.ResourceLibraryScreen
import com.example.lumen.ui.settings.GlobalSettingsScreen
import com.example.lumen.ui.settings.NotificationSettingsScreen
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.timeline.TimelineScreen
import com.example.lumen.ui.tools.ToolsScreen
import com.example.lumen.ui.xuexitong.XuexitongScreen
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private const val ROUTE_HOME = "home"
private const val ROUTE_TIMELINE = "timeline"
private const val ROUTE_TOOLS = "tools"
private const val ROUTE_SETTINGS = "settings"
private const val ROUTE_NOTIFICATION_SETTINGS = "settings/notifications"
private const val ROUTE_DEVELOPER = "settings/developer"
private const val ROUTE_DEVELOPER_PANEL = "settings/developer/panel"
private const val ROUTE_COURSES = "courses"
private const val ROUTE_PERIODS = "periods"
private const val ROUTE_COURSE = "course/{courseId}"
private const val ROUTE_ASSIGNMENT = "form/assignment"
private const val ROUTE_OCR_ASSIGNMENT = "ocr/assignment"
private const val ROUTE_EXAM = "form/exam"
private const val ROUTE_SCHEDULE = "form/schedule"
private const val ROUTE_NOTICE = "form/notice"
private const val ROUTE_ASSIGNMENTS = "list/assignments"
private const val ROUTE_EXAMS = "list/exams"
private const val ROUTE_NOTICES = "list/notices"
private const val ROUTE_TOOLS_RESOURCES = "tools/resources"
private const val ROUTE_TOOL_RESOURCE = "tools/resources/{resourceId}"
private const val ROUTE_TOOLS_MISTAKES = "tools/mistakes"
private const val ROUTE_MISTAKE_NEW = "tools/mistakes/new"
private const val ROUTE_MISTAKE_DETAIL = "tools/mistakes/detail/{mistakeId}"
private const val ROUTE_MISTAKE_PAPER = "tools/mistakes/paper"
private const val ROUTE_XUEXITONG = "xuexitong"

private val mainRoutes = setOf(ROUTE_HOME, ROUTE_TIMELINE, ROUTE_TOOLS, ROUTE_SETTINGS)

@Composable
fun LumenApp(viewModel: LumenViewModel) {
    val context = LocalContext.current
    val data by viewModel.data.collectAsState()
    val developerState by viewModel.developerPreview.collectAsState()
    val navController = rememberNavController()
    val backStackEntry by navController.currentBackStackEntryAsState()
    val route = backStackEntry?.destination?.route
    var showAddSheet by rememberSaveable { mutableStateOf(false) }
    val notificationPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { }

    LaunchedEffect(data, developerState.unlocked) {
        if (!developerState.unlocked) {
            withContext(Dispatchers.Default) {
                NotificationScheduler.sync(context, data)
            }
        }
    }

    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED &&
            !data.prefs.notifications.setupGuideSeen
        ) {
            notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            viewModel.updatePrefs { prefs ->
                prefs.copy(
                    notifications = prefs.notifications.copy(setupGuideSeen = true)
                )
            }
        }
    }

    LaunchedEffect(viewModel) {
        viewModel.messages.collect { message ->
            Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
        }
    }

    fun navigateMain(target: String) {
        navController.navigate(target) {
            popUpTo(navController.graph.findStartDestination().id) { saveState = true }
            launchSingleTop = true
            restoreState = true
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        NavHost(
            navController = navController,
            startDestination = ROUTE_HOME,
            modifier = Modifier.fillMaxSize()
        ) {
            composable(ROUTE_HOME) {
                HomeScreen(
                    data = data,
                    onCourseSettings = { navController.navigate(ROUTE_COURSES) },
                    onGlobalSettings = { navController.navigate(ROUTE_SETTINGS) },
                    onOpenTimeline = { navigateMain(ROUTE_TIMELINE) },
                    onAddAssignment = { navController.navigate(ROUTE_ASSIGNMENT) },
                    onAddExam = { navController.navigate(ROUTE_EXAM) },
                    onAddSchedule = { navController.navigate(ROUTE_SCHEDULE) },
                    onAddNotice = { navController.navigate(ROUTE_NOTICE) },
                    onViewAllAssignments = { navController.navigate(ROUTE_ASSIGNMENTS) },
                    onViewAllExams = { navController.navigate(ROUTE_EXAMS) },
                    onViewAllNotices = { navController.navigate(ROUTE_NOTICES) },
                    onMarkNoticeRead = viewModel::markNoticeRead,
                    onUpdatePrefs = viewModel::updatePrefs
                )
            }
            composable(ROUTE_TIMELINE) {
                TimelineScreen(
                    data = data,
                    onOpenCourseSettings = { navController.navigate(ROUTE_COURSES) }
                )
            }
            composable(ROUTE_TOOLS) {
                ToolsScreen(
                    data = data,
                    onResources = { navController.navigate(ROUTE_TOOLS_RESOURCES) },
                    onMistakes = { navController.navigate(ROUTE_TOOLS_MISTAKES) }
                )
            }
            composable(ROUTE_SETTINGS) {
                GlobalSettingsScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onCourseSettings = { navController.navigate(ROUTE_COURSES) },
                    onXuexitong = { navController.navigate(ROUTE_XUEXITONG) },
                    onNotificationSettings = { navController.navigate(ROUTE_NOTIFICATION_SETTINGS) },
                    onDeveloperPreview = { navController.navigate(ROUTE_DEVELOPER) },
                    developerPreviewActive = developerState.active,
                    onUpdatePrefs = viewModel::updatePrefs,
                    onClearData = {
                        viewModel.clearAllData()
                    }
                )
            }
            composable(ROUTE_NOTIFICATION_SETTINGS) {
                NotificationSettingsScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onUpdatePrefs = viewModel::updatePrefs
                )
            }
            composable(ROUTE_DEVELOPER) {
                DeveloperPasswordScreen(
                    onBack = { navController.popBackStack() },
                    onUnlock = viewModel::enterDeveloperPreview,
                    onUnlocked = {
                        navController.navigate(ROUTE_DEVELOPER_PANEL) {
                            popUpTo(ROUTE_DEVELOPER) { inclusive = true }
                        }
                    }
                )
            }
            composable(ROUTE_DEVELOPER_PANEL) {
                DeveloperPreviewPanelScreen(
                    data = data,
                    state = developerState,
                    onBack = { navController.popBackStack() },
                    onUpdateOptions = viewModel::updateDeveloperOptions,
                    onExit = {
                        viewModel.exitDeveloperPreview()
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_COURSES) {
                CourseSettingsScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onSaveSemester = viewModel::saveSemester,
                    onEditPeriods = { navController.navigate(ROUTE_PERIODS) },
                    onAddCourse = { navController.navigate("course/new") },
                    onEditCourse = { id -> navController.navigate("course/$id") },
                    onDeleteCourse = viewModel::deleteCourse
                )
            }
            composable(ROUTE_PERIODS) {
                PeriodEditorScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onSave = {
                        viewModel.savePeriods(it)
                        navController.popBackStack()
                    }
                )
            }
            composable(
                route = ROUTE_COURSE,
                arguments = listOf(navArgument("courseId") { type = NavType.StringType })
            ) { entry ->
                val courseId = entry.arguments?.getString("courseId")?.takeIf { it != "new" }
                CourseFormScreen(
                    data = data,
                    courseId = courseId,
                    onBack = { navController.popBackStack() },
                    onSave = {
                        viewModel.saveCourse(it)
                        navController.popBackStack()
                    },
                    onDelete = if (courseId != null) {
                        {
                            viewModel.deleteCourse(it)
                            navController.popBackStack()
                        }
                    } else {
                        null
                    }
                )
            }
            composable(ROUTE_OCR_ASSIGNMENT) {
                AssignmentOcrImportScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onImport = { drafts ->
                        viewModel.importOcrAssignments(drafts)
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_ASSIGNMENT) {
                AssignmentFormScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onSave = { title, courseId, courseName, dueDate, dueMinute, notes, reminderOffsets ->
                        viewModel.addAssignment(
                            title,
                            courseId,
                            courseName,
                            dueDate,
                            dueMinute,
                            notes,
                            reminderOffsets
                        )
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_EXAM) {
                ExamFormScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onSave = { title, courseId, courseName, date, start, end, location, notes, openBook, deliveryMode, scoreType, scoreNote, reminderOffsets ->
                        viewModel.addExam(
                            title,
                            courseId,
                            courseName,
                            date,
                            start,
                            end,
                            location,
                            notes,
                            openBook,
                            deliveryMode,
                            scoreType,
                            scoreNote,
                            reminderOffsets
                        )
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_SCHEDULE) {
                ScheduleFormScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onSave = { title, date, start, end, location, notes, category, reminderOffsets ->
                        viewModel.addSchedule(
                            title,
                            date,
                            start,
                            end,
                            location,
                            notes,
                            category,
                            reminderOffsets
                        )
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_NOTICE) {
                NoticeFormScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onSave = { title, summary, deadlineDate, deadlineMinute, urgencyLevel, reminderOffsets ->
                        viewModel.addNotice(
                            title,
                            summary,
                            deadlineDate,
                            deadlineMinute,
                            urgencyLevel,
                            reminderOffsets
                        )
                        navController.popBackStack()
                    },
                    onSaveMany = { notices ->
                        viewModel.addNotices(notices)
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_ASSIGNMENTS) {
                AssignmentListScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onToggle = viewModel::toggleAssignmentDone,
                    onDelete = viewModel::deleteAssignment,
                    onAdd = { navController.navigate(ROUTE_ASSIGNMENT) }
                )
            }
            composable(ROUTE_EXAMS) {
                ExamListScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onToggle = viewModel::toggleExamDone,
                    onDelete = viewModel::deleteExam,
                    onAdd = { navController.navigate(ROUTE_EXAM) }
                )
            }
            composable(ROUTE_NOTICES) {
                NoticeListScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onMarkRead = viewModel::markNoticeRead,
                    onAdd = { navController.navigate(ROUTE_NOTICE) }
                )
            }
            composable(ROUTE_TOOLS_MISTAKES) {
                MistakeBookScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onAdd = { navController.navigate(ROUTE_MISTAKE_NEW) },
                    onOpen = { mistake ->
                        navController.navigate("tools/mistakes/detail/${mistake.id}")
                    },
                    onPaper = { navController.navigate(ROUTE_MISTAKE_PAPER) }
                )
            }
            composable(ROUTE_MISTAKE_NEW) {
                MistakeEditorScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onSave = {
                        viewModel.addMistake(it)
                        navController.popBackStack()
                    }
                )
            }
            composable(
                route = ROUTE_MISTAKE_DETAIL,
                arguments = listOf(navArgument("mistakeId") { type = NavType.StringType })
            ) { entry ->
                val mistakeId = entry.arguments?.getString("mistakeId").orEmpty()
                MistakeDetailScreen(
                    data = data,
                    mistakeId = mistakeId,
                    onBack = { navController.popBackStack() },
                    onSaveAnswer = { answer, explanation ->
                        viewModel.updateMistake(mistakeId) {
                            it.copy(answer = answer, explanation = explanation)
                        }
                    },
                    onReview = { correct -> viewModel.recordMistakeReview(mistakeId, correct) },
                    onDelete = {
                        viewModel.deleteMistake(mistakeId)
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_MISTAKE_PAPER) {
                MistakePaperScreen(
                    mistakes = data.mistakes,
                    onBack = { navController.popBackStack() }
                )
            }
            composable(ROUTE_TOOLS_RESOURCES) {
                ResourceLibraryScreen(
                    data = data,
                    onBack = { navController.popBackStack() },
                    onImport = { uri -> viewModel.importResourceFromUri(uri) },
                    onOpen = { resource ->
                        navController.navigate("tools/resources/${resource.id}")
                    }
                )
            }
            composable(
                route = ROUTE_TOOL_RESOURCE,
                arguments = listOf(navArgument("resourceId") { type = NavType.StringType })
            ) { entry ->
                val resourceId = entry.arguments?.getString("resourceId").orEmpty()
                ResourceDetailScreen(
                    data = data,
                    resourceId = resourceId,
                    onBack = { navController.popBackStack() },
                    onBindCourse = { courseId, courseName ->
                        viewModel.bindResourceCourse(resourceId, courseId, courseName)
                    },
                    onUpdateProgress = { progress ->
                        viewModel.updateResource(resourceId, progressPercent = progress)
                    },
                    onUpdatePosition = { position ->
                        viewModel.updateResource(resourceId, lastPosition = position)
                    },
                    onMarkOpened = {
                        viewModel.updateResource(resourceId, markOpened = true)
                    },
                    onAddNote = { content -> viewModel.addResourceNote(resourceId, content) },
                    onDelete = {
                        viewModel.deleteResource(resourceId)
                        navController.popBackStack()
                    }
                )
            }
            composable(ROUTE_XUEXITONG) {
                XuexitongScreen(
                    data = data,
                    viewModel = viewModel,
                    onBack = { navController.popBackStack() }
                )
            }
        }

        if (route in mainRoutes) {
            val selected = when (route) {
                ROUTE_TIMELINE -> 1
                ROUTE_TOOLS -> 2
                ROUTE_SETTINGS -> 3
                else -> 0
            }
            FloatingPillNavigation(
                modifier = Modifier.align(Alignment.BottomCenter),
                selectedIndex = selected,
                onTabSelected = { index ->
                    when (index) {
                        0 -> navigateMain(ROUTE_HOME)
                        1 -> navigateMain(ROUTE_TIMELINE)
                        2 -> navigateMain(ROUTE_TOOLS)
                        3 -> navigateMain(ROUTE_SETTINGS)
                    }
                },
                onAddClick = { showAddSheet = true }
            )
        }
    }

    if (showAddSheet) {
        AddItemSheet(
            onDismiss = { showAddSheet = false },
            onSelect = { target ->
                showAddSheet = false
                when (target) {
                    AddTarget.ASSIGNMENT -> navController.navigate(ROUTE_ASSIGNMENT)
                    AddTarget.OCR_ASSIGNMENT -> navController.navigate(ROUTE_OCR_ASSIGNMENT)
                    AddTarget.EXAM -> navController.navigate(ROUTE_EXAM)
                    AddTarget.SCHEDULE -> navController.navigate(ROUTE_SCHEDULE)
                }
            }
        )
    }
}
