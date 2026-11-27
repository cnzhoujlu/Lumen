package com.example.lumen.domain

import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.EntrySource
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Notice
import com.example.lumen.data.model.ScheduleItem
import java.time.LocalDateTime

const val DEVELOPER_PASSWORD = "080119"

data class DeveloperPreviewOptions(
    val anonymizeTeachers: Boolean = false,
    val fillSchedules: Boolean = false,
    val fillAssignments: Boolean = false,
    val fillExams: Boolean = false,
    val fillNotices: Boolean = false
) {
    val any: Boolean
        get() = anonymizeTeachers || fillSchedules || fillAssignments || fillExams || fillNotices
}

data class DeveloperPreviewState(
    val unlocked: Boolean = false,
    val options: DeveloperPreviewOptions = DeveloperPreviewOptions()
) {
    val active: Boolean get() = unlocked && options.any
}

/**
 * A display-only facade over the real data. It never changes rooms, course
 * names, meeting times or any other persisted field; it only maps teachers to
 * fictional names and appends clearly separable demo rows while preview is on.
 */
object DeveloperPreviewData {

    val pseudonyms: List<String> = listOf(
        "陈默", "林知远", "周予安", "沈清和", "苏砚", "许星野", "江屿", "顾言",
        "唐棠", "叶澄", "温宁", "陆遥", "宋知夏", "谢云舟", "韩青禾", "白露",
        "秦川", "何遇", "罗一鸣", "梁书言", "孟秋", "段溪", "袁野", "高远",
        "方宁", "石川", "邹雨", "彭越", "董晴", "余墨", "蔡文", "潘序",
        "杜若", "戴星", "姚远", "卢森", "蒋南", "徐来", "夏川", "钟灵",
        "汪洋", "田野", "任真", "姜禾", "范晓", "方圆", "石青", "龙川",
        "万里", "周正", "林深", "顾北", "陈曦", "沈星", "苏禾", "许愿",
        "江雪", "唐宁", "叶川", "温言", "陆川", "宋时", "谢安", "韩叙",
        "白川", "秦朗", "何夕", "罗盘", "梁秋", "孟川", "段云", "袁清"
    )

    fun build(
        base: LumenData,
        options: DeveloperPreviewOptions,
        now: LocalDateTime = LocalDateTime.now()
    ): LumenData {
        var data = base
        if (options.anonymizeTeachers) {
            data = data.copy(courses = anonymizeCourses(data.courses))
        }
        if (options.fillSchedules) {
            data = data.copy(schedules = data.schedules + demoSchedules(data, now))
        }
        if (options.fillAssignments) {
            data = data.copy(assignments = data.assignments + demoAssignments(data, now))
        }
        if (options.fillExams) {
            data = data.copy(exams = data.exams + demoExams(data, now))
        }
        if (options.fillNotices) {
            data = data.copy(notices = data.notices + demoNotices(now))
        }
        return data
    }

    private fun anonymizeCourses(courses: List<Course>): List<Course> {
        val realNames = courses
            .flatMap { course -> listOf(course.teacher) + course.slots.map { it.teacher } }
            .filter { it.isNotBlank() }
            .distinct()
            .sorted()
        val mapping = realNames.withIndex().associate { (index, name) ->
            name to pseudonyms[index % pseudonyms.size]
        }
        return courses.map { course ->
            course.copy(
                teacher = mapping[course.teacher] ?: course.teacher,
                slots = course.slots.map { slot ->
                    if (slot.teacher.isBlank()) {
                        slot
                    } else {
                        slot.copy(teacher = mapping[slot.teacher] ?: slot.teacher)
                    }
                }
            )
        }
    }

    private fun demoSchedules(data: LumenData, now: LocalDateTime): List<ScheduleItem> {
        val today = now.toLocalDate()
        return listOf(
            ScheduleItem(
                id = "dev-schedule-1",
                title = "人工智能前沿讲座",
                dateIso = today.toString(),
                startMinute = 19 * 60,
                endMinute = 20 * 60 + 30,
                location = "大学生活动中心 · 报告厅",
                notes = "签到后可领取讲座手册",
                category = "LECTURE"
            ),
            ScheduleItem(
                id = "dev-schedule-2",
                title = "班费与实验材料缴费",
                dateIso = today.plusDays(1).toString(),
                startMinute = 12 * 60,
                endMinute = 13 * 60,
                location = "财务处 1 号窗口",
                notes = "带上校园卡",
                category = "PAYMENT"
            ),
            ScheduleItem(
                id = "dev-schedule-3",
                title = "课题小组聚餐",
                dateIso = today.plusDays(2).toString(),
                startMinute = 18 * 60,
                endMinute = 19 * 60 + 30,
                location = "学校旁的餐厅",
                notes = "讨论下周展示分工",
                category = "SOCIAL"
            )
        )
    }

    private fun demoAssignments(data: LumenData, now: LocalDateTime): List<Assignment> {
        val today = now.toLocalDate()
        val courses = data.courses
        val items = listOf(
            DemoAssignment("第三章习题", 1, 23, 59, 0, "完成课后习题并拍照提交", "学习通", "com.chaoxing.mobile"),
            DemoAssignment("实验报告：光的干涉", 2, 18, 0, 1, "包含实验数据、误差分析与思考题", "雨课堂", "com.yuketang.app"),
            DemoAssignment("英语单元测验", 3, 20, 0, 2, "Unit 4–5 词汇与阅读", "学习通", "com.chaoxing.mobile"),
            DemoAssignment("小组展示 PPT", 4, 10, 0, 3, "每组 8 分钟，提交 PDF 备份", "微信", "com.tencent.mm"),
            DemoAssignment("课程论文提纲", 5, 23, 59, 4, "不少于 800 字，附参考书目", "WPS", "cn.wps.moffice_eng"),
            DemoAssignment("程序设计作业 4", 6, 22, 0, 5, "提交源代码与运行截图", "PTA", "com.pintia.app"),
            DemoAssignment("读书笔记", 8, 23, 59, 6, "围绕课程指定章节写 1000 字", "豆包", "com.larus.nova"),
            DemoAssignment("章节自测", 10, 23, 59, 7, "限时 40 分钟，可重做一次", "学习通", "com.chaoxing.mobile")
        )
        return items.mapIndexed { index, item ->
            val course = courses.getOrNull(index % courses.size.coerceAtLeast(1))
            val due = dueAt(today, item.days, item.hour, item.minute, item.second)
            Assignment(
                id = "dev-assignment-${index + 1}",
                title = item.title,
                courseId = course?.id,
                courseName = course?.name.orEmpty(),
                dueDateIso = due.first,
                dueMinute = due.second,
                dueSecond = item.second,
                notes = item.notes,
                source = EntrySource.MANUAL,
                sourcePlatform = item.platform,
                sourcePackage = item.packageName,
                importedFromScreenshot = true,
                createdAt = System.currentTimeMillis() - index * 60_000L
            )
        }
    }

    private fun demoExams(data: LumenData, now: LocalDateTime): List<Exam> {
        val today = now.toLocalDate()
        val courses = data.courses
        val titles = listOf("期中测试", "单元测验", "模拟考试", "课程测验", "期末考试", "补考")
        return titles.mapIndexed { index, suffix ->
            val course = courses.getOrNull((index + 1) % courses.size.coerceAtLeast(1))
            val room = course?.normalizedSlots
                ?.firstOrNull { it.room.isNotBlank() }
                ?.room
                ?: course?.room.orEmpty()
                .ifBlank { "待定" }
            val date = today.plusDays(2L + index * 3L)
            val start = if (index % 2 == 0) 9 * 60 else 14 * 60
            Exam(
                id = "dev-exam-${index + 1}",
                title = "${course?.name ?: "综合课程"} · $suffix",
                courseId = course?.id,
                courseName = course?.name.orEmpty(),
                dateIso = date.toString(),
                startMinute = start,
                endMinute = start + 120,
                location = room,
                notes = "请提前 20 分钟到场，携带学生证",
                openBook = when (index % 3) {
                    0 -> true
                    1 -> false
                    else -> null
                },
                deliveryMode = if (index % 4 == 3) "ONLINE" else "OFFLINE",
                scoreType = when (index % 3) {
                    0 -> "RAW"
                    1 -> "WEIGHTED"
                    else -> "SCALED"
                },
                scoreNote = if (index % 2 == 0) "平时 30% + 期末 70%" else ""
            )
        }
    }

    private fun demoNotices(now: LocalDateTime): List<Notice> {
        val today = now.toLocalDate()
        val items = listOf(
            DemoTriple("缴费通知：实验材料费", "请在本周内完成实验材料费缴纳，逾期会影响实验课安排。", 1, 2),
            DemoTriple("讲座报名：人工智能前沿", "本周四晚报告厅开放 120 个名额，感兴趣的同学请提前报名。", 2, 1),
            DemoTriple("考试安排更新", "部分考场调整，请重新查看考试模块中的地点与时间。", 1, 3),
            DemoTriple("奖学金材料提交", "综合素质测评材料请于本周五前交至辅导员办公室。", 3, 2),
            DemoTriple("图书馆闭馆提醒", "周六上午图书馆设备维护，闭馆半天。", 4, 1),
            DemoTriple("班会通知", "周日晚 19:00 在教室召开班会，请准时参加。", 5, 1),
            DemoTriple("校园网络维护", "夜间 23:00–次日 2:00 校园网可能短暂中断。", 6, 1)
        )
        return items.mapIndexed { index, item ->
            val deadline = today.plusDays(item.days.toLong())
            Notice(
                id = "dev-notice-${index + 1}",
                title = item.title,
                summary = item.summary,
                read = index >= 5,
                deadlineDateIso = deadline.toString(),
                deadlineMinute = 21 * 60,
                urgencyLevel = item.urgency
            )
        }
    }

    private fun dueAt(
        today: java.time.LocalDate,
        days: Long,
        hour: Int,
        minute: Int,
        second: Int
    ): Pair<String, Int> =
        today.plusDays(days).toString() to (hour * 60 + minute)

    private data class DemoAssignment(
        val title: String,
        val days: Long,
        val hour: Int,
        val minute: Int,
        val second: Int,
        val notes: String,
        val platform: String,
        val packageName: String
    )

    private data class DemoTriple(
        val title: String,
        val summary: String,
        val days: Int,
        val urgency: Int
    )
}
