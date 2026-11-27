import XCTest

/// UI test that drives the real app through its main surfaces and records every
/// screen as a screenshot attachment. The test is intentionally *adaptive*: it
/// enumerates whatever tabs the app exposes, and only drills into a detail page
/// when a tappable card actually exists, so it keeps passing while the product is
/// still growing.
///
/// The app seeds rich mock data when `CI=true` (see MockDataManager), which is why
/// the detail pages below have content to show.
final class LumenAppUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScreenshots() throws {
        let app = XCUIApplication()
        app.launchEnvironment["CI"] = "true"
        app.launchEnvironment["UITEST_SEED"] = "1"
        app.launchArguments += ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        XCTAssertTrue(
            app.wait(for: .runningForeground, timeout: 30),
            "App did not reach the foreground"
        )

        // Give SwiftData time to finish loading and the first layout to settle.
        wait(seconds: 3)

        // A seeded semester is the cheapest proof that MockDataManager ran:
        // without it the header reads "学期未设置".
        let seededWeek = app.staticTexts
            .matching(NSPredicate(format: "label CONTAINS %@", "第 12 周"))
            .firstMatch
        XCTAssertTrue(
            seededWeek.waitForExistence(timeout: 15),
            "Seeded semester missing — MockDataManager probably did not run"
        )
        attach(app, name: "01-首屏-首页")

        // 1. Walk every tab the tab bar exposes. The count is discovered at
        //    runtime, so adding or reordering tabs does not break the suite.
        let tabs = app.tabBars.firstMatch
        if tabs.waitForExistence(timeout: 10) {
            let buttons = tabs.buttons
            let count = buttons.count
            for index in 0..<count {
                let button = buttons.element(boundBy: index)
                guard button.exists, button.isHittable else { continue }
                button.tap()
                wait(seconds: 2)
                attach(app, name: "02-标签-\(index + 1)-\(button.label)")
            }
        }

        // 2. Mistakes live inside the tools tab. Look for the tile by label
        //    rather than by hard-coded position.
        openTab(containing: "资料库", in: app)
        wait(seconds: 2)

        let mistakeTile = app.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "错题本"))
            .firstMatch
        if mistakeTile.waitForExistence(timeout: 5), mistakeTile.isHittable {
            mistakeTile.tap()
            wait(seconds: 2)
            attach(app, name: "03-错题本-列表")

            let card = app.buttons.matching(identifier: "mistake.card").firstMatch
            if card.waitForExistence(timeout: 5), card.isHittable {
                card.tap()
                wait(seconds: 2)
                attach(app, name: "04-错题本-详情")
                goBack(in: app)
                wait(seconds: 1)
            }
            goBack(in: app)
        }

        // 3. Timeline: tap the first course/exam block if the seeded day has one.
        openTab(containing: "时间线", in: app)
        wait(seconds: 2)

        let block = app.descendants(matching: .any)
            .matching(identifier: "timeline.block")
            .firstMatch
        if block.waitForExistence(timeout: 5), block.isHittable {
            block.tap()
            wait(seconds: 2)
            attach(app, name: "05-时间线-详情")

            let done = app.buttons["sheet.done"]
            if done.waitForExistence(timeout: 3) {
                done.tap()
            } else {
                app.swipeDown()
            }
            wait(seconds: 1)
        }

        // 4. Back to home as a final "everything still works" state.
        openTab(containing: "首页", in: app)
        wait(seconds: 2)
        attach(app, name: "06-回到首页")
    }

    // MARK: - Helpers

    /// Finds a tab whose label contains `title`, falling back to no-op when the
    /// tab bar is missing.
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

    /// Saves a full-screen screenshot into the result bundle. `.keepAlways` is
    /// required, otherwise XCTest strips attachments from passing tests.
    private func attach(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func wait(seconds: TimeInterval) {
        // Pumps the run loop so the app keeps rendering/animating while we wait.
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }
}
