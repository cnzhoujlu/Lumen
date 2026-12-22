import XCTest

/// End-to-end walkthrough that records every meaningful screen into the result
/// bundle: the login gate, the tab roots, the quick-add forms, course editing,
/// mistakes, the timeline detail sheet, the account page and the scrolled home.
///
/// The test is intentionally *adaptive*: tabs are discovered at runtime and
/// detail pages are only opened when a tappable card actually exists, so the
/// suite keeps working while the product grows.
final class LumenAppUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScreenshots() throws {
        let app = XCUIApplication()
        app.launchEnvironment["CI"] = "true"
        app.launchEnvironment["UITEST_SEED"] = "1"
        app.launchArguments += ["-UITestResetAuth", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "App did not reach the foreground")

        signIn(app)

        // Login gate finished; the tab bar is the reliable "app is ready" signal.
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20), "App did not reach the tab bar")
        wait(seconds: 2)

        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "第 12 周")).firstMatch
                .waitForExistence(timeout: 15),
            "Seeded semester missing — MockDataManager probably did not run"
        )
        attach(app, name: "01-首页")

        walkTabs(app)
        captureQuickAddAndForms(app)
        captureCourseFlow(app)
        captureMistakes(app)
        captureResources(app)
        captureGlobalSearch(app)
        captureTimelineDetail(app)
        captureAccount(app)

        openTab(containing: "首页", in: app)
        wait(seconds: 1)
        app.swipeUp()
        wait(seconds: 2)
        attach(app, name: "16-首页-上滑")
    }

    @MainActor
    func testStudybuddyParityFlow() throws {
        let app = XCUIApplication()
        app.launchEnvironment["CI"] = "true"
        app.launchEnvironment["UITEST_SEED"] = "1"
        app.launchArguments += ["-UITestResetAuth", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "App did not reach the foreground")
        signIn(app)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20), "App did not reach the tab bar")
        openTab(containing: "Studybuddy", in: app)
        wait(seconds: 2)

        let allSessions = app.descendants(matching: .any).matching(identifier: "studybuddy.allSessions").firstMatch
        XCTAssertTrue(reveal(allSessions, in: app), "全部自测入口不存在")
        allSessions.tap()
        XCTAssertTrue(app.navigationBars["全部自测"].waitForExistence(timeout: 10), "全部自测页未打开")
        XCTAssertTrue(app.staticTexts["2024 期末 · 自测"].waitForExistence(timeout: 5), "自测标题未显示")
        XCTAssertTrue(app.staticTexts["2024 期末 · 错题重练"].waitForExistence(timeout: 5), "重练记录标题未显示")
        XCTAssertTrue(app.staticTexts["本轮错题重练"].waitForExistence(timeout: 5), "本轮错题重练标签缺失")
        attach(app, name: "17-全部自测")
        goBack(in: app)
        wait(seconds: 1)

        let bank = app.descendants(matching: .any).matching(identifier: "questionbank.entry").firstMatch
        for _ in 0..<6 {
            if bank.exists, bank.isHittable { break }
            app.swipeDown()
            wait(seconds: 0.4)
        }
        XCTAssertTrue(bank.waitForExistence(timeout: 10), "题库入口不存在")
        bank.tap()
        XCTAssertTrue(app.buttons["questionbank.start"].waitForExistence(timeout: 10), "题库根页缺少开始自测")
        app.buttons["questionbank.start"].tap()
        XCTAssertTrue(app.navigationBars["自测设置"].waitForExistence(timeout: 5), "自测设置页未打开")
        XCTAssertTrue(
            app.staticTexts["高等数学、大学物理"].waitForExistence(timeout: 5),
            "自测默认标题预览不正确"
        )
        if app.buttons["取消"].exists, app.buttons["取消"].isHittable {
            app.buttons["取消"].tap()
        }
        wait(seconds: 1)

        let mistakesSegment = app.segmentedControls.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "错题本"))
            .firstMatch
        if mistakesSegment.waitForExistence(timeout: 5) {
            mistakesSegment.tap()
            XCTAssertTrue(
                reveal(app.staticTexts["错题本重练"], in: app),
                "错题本最近复习缺少错题本重练标签"
            )
            attach(app, name: "18-错题本最近复习")

            let mistakeCourse = app.descendants(matching: .any)
                .matching(identifier: "mistake.course.高等数学")
                .firstMatch
            XCTAssertTrue(reveal(mistakeCourse, in: app), "错题课程入口不可见")
            mistakeCourse.tap()
            XCTAssertTrue(app.navigationBars["高等数学"].waitForExistence(timeout: 5), "错题课程详情未打开")
            XCTAssertTrue(app.buttons["开始复习"].waitForExistence(timeout: 5), "错题课程缺少开始复习")
            XCTAssertTrue(app.buttons["从题库添加"].waitForExistence(timeout: 5), "错题课程缺少从题库添加")
            attach(app, name: "19-错题课程")
            goBack(in: app)
            wait(seconds: 1)
        }
        let selfTestSegment = app.segmentedControls.buttons["自测"]
        for _ in 0..<6 {
            if selfTestSegment.exists, selfTestSegment.isHittable { break }
            app.swipeDown()
            wait(seconds: 0.4)
        }
        if selfTestSegment.exists, selfTestSegment.isHittable {
            selfTestSegment.tap()
        }
        wait(seconds: 1)

        let course = app.descendants(matching: .any).matching(identifier: "questionbank.course.大学物理").firstMatch
        XCTAssertTrue(reveal(course, in: app), "课程入口不可见")
        course.tap()
        let source = app.descendants(matching: .any).matching(identifier: "questionbank.source.课堂练习").firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 10), "来源自动文件夹缺失")
        source.tap()
        XCTAssertTrue(reveal(app.staticTexts["力的单位"], in: app), "来源题目未显示")
        attach(app, name: "20-题库来源")

        goBack(in: app)
        goBack(in: app)
        wait(seconds: 1)
        let mathCourse = app.descendants(matching: .any)
            .matching(identifier: "questionbank.course.高等数学")
            .firstMatch
        XCTAssertTrue(reveal(mathCourse, in: app), "高等数学课程入口不可见")
        mathCourse.tap()
        let finalSource = app.descendants(matching: .any)
            .matching(identifier: "questionbank.source.2024 期末")
            .firstMatch
        XCTAssertTrue(reveal(finalSource, in: app), "期末来源文件夹不可见")
        finalSource.tap()
        let firstFolder = app.descendants(matching: .any)
            .matching(identifier: "questionbank.folder.第一章")
            .firstMatch
        XCTAssertTrue(reveal(firstFolder, in: app), "自定义文件夹不可见")
        firstFolder.tap()
        XCTAssertTrue(
            reveal(app.staticTexts["极限"], in: app),
            "子文件夹未显示"
        )
        attach(app, name: "21-题库子文件夹")
    }

    // MARK: - Sign in

    private func signIn(_ app: XCUIApplication) {
        let appleButton = app.buttons["login.apple"]
        XCTAssertTrue(appleButton.waitForExistence(timeout: 20), "Login screen did not appear")
        wait(seconds: 1)
        attach(app, name: "00-登录页")

        // Apple opens the system sheet, which XCUITest cannot drive here; the
        // CloudBase SMS flow covers the same session pipeline.
        let consent = app.buttons["login.consent"]
        if consent.waitForExistence(timeout: 3), consent.isHittable {
            consent.tap()
        }
        type("13800000000", into: app.textFields["login.phone"], app: app)
        let send = app.buttons["login.send"]
        if send.waitForExistence(timeout: 5), !send.isHittable { app.swipeUp() }
        send.tap()
        wait(seconds: 1)

        let codeField = app.textFields["login.code"]
        XCTAssertTrue(codeField.waitForExistence(timeout: 5))
        type("123456", into: codeField, app: app)
        wait(seconds: 1)

        let submit = app.buttons["login.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        if !submit.isHittable { app.swipeUp() }
        submit.tap()
    }

    // MARK: - Tabs

    private func walkTabs(_ app: XCUIApplication) {
        let tabs = app.tabBars.firstMatch
        guard tabs.waitForExistence(timeout: 10) else { return }
        let buttons = tabs.buttons
        for index in 0..<buttons.count {
            let button = buttons.element(boundBy: index)
            guard button.exists, button.isHittable else { continue }
            button.tap()
            wait(seconds: 2)
            attach(app, name: "02-标签-\(index + 1)-\(button.label)")
        }
    }

    // MARK: - Quick add + forms

    private func captureQuickAddAndForms(_ app: XCUIApplication) {
        openTab(containing: "首页", in: app)
        wait(seconds: 1)

        // Assignment form, through the quick-add sheet.
        let fab = app.buttons["快速添加"]
        guard fab.waitForExistence(timeout: 5), fab.isHittable else { return }
        fab.tap()
        wait(seconds: 1)
        attach(app, name: "03-快速添加")

        let assignmentOption = app.buttons["quickadd.assignment"]
        if assignmentOption.waitForExistence(timeout: 5) {
            assignmentOption.tap()
            wait(seconds: 2)
            attach(app, name: "04-表单-作业")
            goBack(in: app)
            wait(seconds: 1)
        }

        // Exam form.
        if fab.waitForExistence(timeout: 5), fab.isHittable {
            fab.tap()
            wait(seconds: 1)
            let examOption = app.buttons["quickadd.exam"]
            if examOption.waitForExistence(timeout: 5) {
                examOption.tap()
                wait(seconds: 2)
                attach(app, name: "05-表单-考试")
                goBack(in: app)
                wait(seconds: 1)
            }
        }

        // Notice form.
        if fab.waitForExistence(timeout: 5), fab.isHittable {
            fab.tap()
            wait(seconds: 1)
            let noticeOption = app.buttons["quickadd.notice"]
            if noticeOption.waitForExistence(timeout: 5) {
                noticeOption.tap()
                wait(seconds: 2)
                attach(app, name: "06-表单-通知")
                goBack(in: app)
                wait(seconds: 1)
            }
        }

        // Screenshot / OCR import.
        if fab.waitForExistence(timeout: 5), fab.isHittable {
            fab.tap()
            wait(seconds: 1)
            let ocrOption = app.buttons["quickadd.ocr"]
            if ocrOption.waitForExistence(timeout: 5) {
                ocrOption.tap()
                wait(seconds: 2)
                attach(app, name: "07-识图导入")
                goBack(in: app)
                wait(seconds: 1)
            }
        }
    }

    // MARK: - Courses

    private func captureCourseFlow(_ app: XCUIApplication) {
        openTab(containing: "资料库", in: app)
        wait(seconds: 1)

        let courseTile = app.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "课程表"))
            .firstMatch
        guard courseTile.waitForExistence(timeout: 5), courseTile.isHittable else { return }
        courseTile.tap()
        wait(seconds: 2)
        attach(app, name: "07-课程设置")

        let addCourse = app.descendants(matching: .any).matching(identifier: "course.add").firstMatch
        if addCourse.waitForExistence(timeout: 5), addCourse.isHittable {
            addCourse.tap()
            wait(seconds: 2)
            attach(app, name: "08-表单-课程")
            goBack(in: app)
            wait(seconds: 1)
        }
        goBack(in: app)
    }

    // MARK: - Mistakes

    private func captureMistakes(_ app: XCUIApplication) {
        openTab(containing: "资料库", in: app)
        wait(seconds: 1)

        let mistakeTile = app.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "错题本"))
            .firstMatch
        guard mistakeTile.waitForExistence(timeout: 5), mistakeTile.isHittable else { return }
        mistakeTile.tap()
        wait(seconds: 2)
        attach(app, name: "09-错题本-列表")

        // Editor.
        let editor = app.buttons["录入错题"]
        if editor.waitForExistence(timeout: 5), editor.isHittable {
            editor.tap()
            wait(seconds: 2)
            attach(app, name: "10-表单-错题")
            goBack(in: app)
            wait(seconds: 1)
        }

        // Paper builder.
        let paper = app.buttons["组卷"]
        if paper.waitForExistence(timeout: 5), paper.isHittable {
            paper.tap()
            wait(seconds: 3)
            attach(app, name: "11-组卷")
            goBack(in: app)
            wait(seconds: 1)
        }

        let card = app.buttons.matching(identifier: "mistake.card").firstMatch
        if card.waitForExistence(timeout: 5), card.isHittable {
            card.tap()
            wait(seconds: 2)
            attach(app, name: "12-错题本-详情")
            goBack(in: app)
            wait(seconds: 1)
        }
        goBack(in: app)
    }

    // MARK: - Resources

    private func captureResources(_ app: XCUIApplication) {
        openTab(containing: "资料库", in: app)
        wait(seconds: 1)

        let resourceTile = app.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "份资料"))
            .firstMatch
        guard resourceTile.waitForExistence(timeout: 5), resourceTile.isHittable else { return }
        resourceTile.tap()
        wait(seconds: 2)
        attach(app, name: "13-资料库-列表")

        let card = app.descendants(matching: .any)
            .matching(identifier: "resource.card")
            .firstMatch
        if card.waitForExistence(timeout: 5), card.isHittable {
            card.tap()
            wait(seconds: 2)
            attach(app, name: "14-资料-详情")
            goBack(in: app)
            wait(seconds: 1)
        }
        goBack(in: app)
    }

    // MARK: - Global search

    private func captureGlobalSearch(_ app: XCUIApplication) {
        openTab(containing: "首页", in: app)
        wait(seconds: 1)

        let search = app.buttons["global.search"].firstMatch
        guard search.waitForExistence(timeout: 5), search.isHittable else { return }
        search.tap()
        wait(seconds: 1)

        let field = app.textFields["global.search.field"]
        if field.waitForExistence(timeout: 5) {
            field.tap()
            type("数学", into: field, app: app)
            wait(seconds: 2)
        }
        attach(app, name: "15-全局搜索")

        let done = app.navigationBars.buttons["完成"]
        if done.waitForExistence(timeout: 3) {
            done.tap()
        }
        wait(seconds: 1)
    }

    // MARK: - Timeline

    private func captureTimelineDetail(_ app: XCUIApplication) {
        openTab(containing: "时间线", in: app)
        wait(seconds: 2)

        let agenda = app.buttons["日程与课程列表"].firstMatch
        if agenda.waitForExistence(timeout: 3), agenda.isHittable {
            agenda.tap()
            wait(seconds: 2)
            attach(app, name: "16-日程与课程")
            goBack(in: app)
            wait(seconds: 1)
        }

        let block = app.descendants(matching: .any)
            .matching(identifier: "timeline.block")
            .firstMatch
        guard block.waitForExistence(timeout: 5), block.isHittable else { return }
        block.tap()
        wait(seconds: 2)
        attach(app, name: "11-时间线-详情")

        let done = app.buttons["sheet.done"]
        if done.waitForExistence(timeout: 3) {
            done.tap()
        } else {
            app.swipeDown()
        }
        wait(seconds: 1)
    }

    // MARK: - Account

    private func captureAccount(_ app: XCUIApplication) {
        openTab(containing: "首页", in: app)
        wait(seconds: 1)

        let profile = app.descendants(matching: .any).matching(identifier: "home.profile").firstMatch
        guard profile.waitForExistence(timeout: 5), profile.isHittable else { return }
        profile.tap()
        wait(seconds: 2)

        let signOut = app.buttons["account.signout"]
        if signOut.waitForExistence(timeout: 5) {
            attach(app, name: "12-账号")
            goBack(in: app)
        }
        wait(seconds: 1)
    }

    // MARK: - Helpers

    private func openTab(containing title: String, in app: XCUIApplication) {
        let tabs = app.tabBars.firstMatch
        guard tabs.waitForExistence(timeout: 5) else { return }
        let button = tabs.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        if button.exists, button.isHittable {
            button.tap()
        }
    }

    private func goBack(in app: XCUIApplication) {
        let back = app.navigationBars.buttons.firstMatch
        if back.exists, back.isHittable {
            back.tap()
        }
    }

    private func type(_ text: String, into element: XCUIElement, app: XCUIApplication) {
        guard element.waitForExistence(timeout: 5) else { return }
        element.tap()
        wait(seconds: 0.3)
        element.typeText(text)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 6) -> Bool {
        for _ in 0..<attempts {
            if element.exists, element.isHittable { return true }
            app.swipeUp()
            wait(seconds: 0.4)
        }
        return element.exists && element.isHittable
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func wait(seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }
}
