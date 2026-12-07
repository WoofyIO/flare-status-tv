import XCTest

/// Up and down on the remote must walk through the whole of a monitor's
/// detail screen, whatever it contains.
final class DetailScrollUITests: RemoteTestCase {
    private var summary: XCUIElement { app.descendants(matching: .any).matching(identifier: "detail-summary").firstMatch }
    private var history: XCUIElement { app.descendants(matching: .any).matching(identifier: "detail-history").firstMatch }
    private var outagesHeading: XCUIElement { app.descendants(matching: .any).matching(identifier: "detail-outages-heading").firstMatch }
    private var lastOutage: XCUIElement { app.buttons["detail-last-outage"] }

    /// Walks from the top of the open detail screen to its end and back.
    /// Returns what took focus on the way down.
    @discardableResult
    private func walkDetail(_ what: String, shot: String? = nil) -> [String] {
        XCTAssertTrue(summary.waitForExistence(timeout: 30), "\(what): the detail screen did not open")
        pause(1)
        XCTAssertTrue(focused.exists, "\(what): nothing has focus when the screen opens, so the remote does nothing")
        XCTAssertEqual(focusedName, "detail-summary", "\(what): focus should start at the top")
        if let shot { screenshot("\(shot)-top") }

        let hasOutages = lastOutage.exists
        let end = hasOutages ? lastOutage : outagesHeading
        let endName = hasOutages ? "detail-last-outage" : "detail-outages-heading"
        var visited = [focusedName]
        for _ in 0..<40 {
            if focusedName == endName { break }
            remote.press(.down)
            pause(0.45)
            if visited.last != focusedName { visited.append(focusedName) }
        }
        pause(0.6)
        XCTAssertEqual(focusedName, endName, "\(what): focus never reached the end; visited \(visited)")
        XCTAssertTrue(end.isHittable, "\(what): the last section is still off screen")
        XCTAssertTrue(visited.contains("detail-history"), "\(what): the daily uptime strip was skipped; visited \(visited)")
        XCTAssertTrue(visited.contains("detail-outages-heading"), "\(what): the outages heading was skipped; visited \(visited)")
        if let shot { screenshot("\(shot)-bottom") }

        // The history strip must be fully on screen when it has focus.
        press(.up, until: { focusedName == "detail-history" }, limit: 40, "\(what): focus should climb back to the daily uptime strip")
        pause(0.6)
        let screen = app.windows.firstMatch.frame
        let strip = history.frame
        XCTAssertTrue(strip.minX >= 60 && strip.maxX <= screen.width - 60 && strip.minY >= 0 && strip.maxY <= screen.height,
                      "\(what): the daily uptime strip \(strip) is not inside the screen \(screen)")
        if let shot { screenshot("\(shot)-history") }

        press(.up, until: { focusedName == "detail-summary" }, limit: 40, "\(what): focus should climb back to the top")
        pause(0.6)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Uptime, last'")).firstMatch.isHittable,
                      "\(what): the top of the screen did not come back")
        return visited
    }

    func testMonitorWithNoOutagesScrollsToTheEnd() {
        launch(demo: "outage", ["-open", "homepage"])
        let visited = walkDetail("no outages", shot: "detail-no-outages")
        XCTAssertFalse(lastOutage.exists, "the sample Homepage monitor should have no outages")
        XCTAssertTrue(visited.contains("detail-chart"), "visited \(visited)")
    }

    func testMonitorWithManyOutagesScrollsToTheLastOne() {
        launch(demo: "outage", ["-open", "queue"])
        let visited = walkDetail("many outages", shot: "detail-many-outages")
        XCTAssertGreaterThanOrEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'detail-'")).count, 14)
        XCTAssertGreaterThan(visited.count, 14, "visited \(visited)")
    }

    func testHeartbeatAndDownMonitorsScroll() {
        // A heartbeat monitor, and one that is down right now.
        launch(demo: "outage", ["-open", "backup"])
        walkDetail("heartbeat")
        app.terminate()
        launch(demo: "outage", ["-open", "payments-api"])
        walkDetail("down monitor")
    }

    /// Opened the way a person does, from the dashboard.
    func testDetailOpenedFromTheDashboardTakesFocus() {
        launch(demo: "healthy")
        XCTAssertTrue(app.buttons["monitor-homepage"].waitForExistence(timeout: 30))
        press(.down, until: { focusedName.hasPrefix("monitor-") }, limit: 3, "a tile should have focus")
        remote.press(.select)
        walkDetail("opened from the dashboard")
        remote.press(.menu)
        XCTAssertTrue(app.buttons["monitor-homepage"].waitForExistence(timeout: 5), "Menu should return to the dashboard")
    }

    /// Notices above and below the tiles can be reached too.
    func testMaintenanceNoticesCanBeReached() {
        launch(demo: "outage")
        let upcoming = app.descendants(matching: .any).matching(identifier: "upcoming-0").firstMatch
        let active = app.descendants(matching: .any).matching(identifier: "notice-0").firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 30))
        XCTAssertTrue(upcoming.exists, "the sample should have an upcoming maintenance notice")
        press(.down, until: { focusedName == "upcoming-0" }, limit: 30, "focus should reach the notice below the last group")
        pause(0.6)
        XCTAssertTrue(upcoming.isHittable, "the upcoming maintenance notice is off screen")
        screenshot("dashboard-upcoming-maintenance-at-the-bottom")
        press(.up, until: { focusedName == "notice-0" || app.buttons["Settings"].hasFocus || app.buttons["sample-data-badge"].hasFocus }, limit: 30, "focus should climb back up")
        XCTAssertEqual(focusedName, "notice-0", "the active maintenance notice at the top could not be reached")
        XCTAssertTrue(active.isHittable)
    }

    /// Local only: `TEST_RUNNER_STATUS_URL` and `TEST_RUNNER_MONITOR_IDS` (comma
    /// separated) name a real status page and monitors on it. Never commit them.
    func testLiveMonitorsScroll() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["STATUS_URL"], !url.isEmpty,
              let ids = environment["MONITOR_IDS"]?.split(separator: ",").map(String.init), !ids.isEmpty
        else { throw XCTSkip("no live status page given") }
        for (index, id) in ids.enumerated() {
            app.terminate()
            app.launchArguments = ["-url", url, "-open", id]
            app.launch()
            let visited = walkDetail("live monitor \(index + 1)", shot: "live-detail-\(index + 1)")
            print("LIVE monitor \(index + 1): \(visited.count) stops, outage rows: \(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'detail-'")).count)")
        }
    }
}
