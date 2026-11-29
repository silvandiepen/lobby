// SPDX-License-Identifier: MPL-2.0
import XCTest

/// "Turn off with countdown", start to end, with a screenshot of each step: the parent's sheet with
/// the countdown and while it runs, a child's screen mid-countdown, a film that goes on with the
/// last-minute overlay, and the resting screen at zero. Not part of the automated suite: it skips
/// unless `build/kidcountdown-walkthrough.json` exists.
///
///     { "screenshots": "/absolute/path" }
///
/// Against the test server of the scheme (`TestServers`): the test adds the kids viewer "Tig".
final class KidCountdownWalkthrough: LobbyUITestCase {
    private struct Plan: Decodable {
        var screenshots: String
    }

    private func plan(file: StaticString = #filePath) throws -> Plan {
        let json = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "build/kidcountdown-walkthrough.json")
        guard let data = try? Data(contentsOf: json) else {
            throw XCTSkip("No build/kidcountdown-walkthrough.json: the walkthrough was not asked for.")
        }
        return try JSONDecoder().decode(Plan.self, from: data)
    }

    private var prefix: String { app.windows.firstMatch.frame.width > 700 ? "ipad" : "iphone" }

    private func save(_ name: String, _ plan: Plan, wait seconds: Double = 1.5) throws {
        Thread.sleep(forTimeInterval: seconds)
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: plan.screenshots).appending(path: "\(prefix)-\(name).png"))
    }

    private func countdown(seconds: Int, minutes: Int, tig: String, _ server: TestServers.Paired) async throws {
        var request = URLRequest(url: server.url.appending(path: "v1/profiles/\(tig)/kids/countdown"))
        request.httpMethod = "PUT"
        request.setValue("Bearer \(server.managerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["seconds": seconds, "minutes": minutes])
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, String(decoding: data, as: UTF8.self))
    }

    func testTheCountdown() async throws {
        let plan = try plan()
        let servers = try TestServers.load()
        let manager = ManagerAPI(server: servers.paired)
        try await manager.removeOtherDevices()
        try await manager.addViewer("Tig")
        addTeardownBlock {
            try await manager.removeOtherDevices()
            try await manager.removeViewer("Tig")
        }
        guard try await manager.setKids(["allowedGroupIds": try await manager.groupIDs()], ofViewer: "Tig") else {
            throw XCTSkip("This Lobby Server does not know kids viewers yet.")
        }
        app.launchArguments = ["-lobby-mute", "YES", "-lobby-namespace", "kidcountdown-shots", "-lobby-reset", "YES"]
        app.launch()
        typeAddress(servers.paired.url)
        waitFor(app.buttons["connect.pair"], "Pair").tap()
        try skipWithoutAKeychain(unless: "connect.code")
        let code = waitFor(element("connect.code"), "The pairing code")
        try await manager.approve(code: (code.value as? String ?? "").filter(\.isNumber), role: "manager")
        waitFor(app.buttons["profile.Alex"], "The viewer picker").tap()

        // The parent: the sheet with the option, then while it runs.
        waitFor(element("kidsNow.Tig"), "The kids row").tap()
        waitFor(element("kidMode.status"), "The sheet")
        element("kidMode.countdown.5").tap()
        try save("1-parent-sheet", plan)
        element("kidMode.countdown.start").tap()
        waitFor(element("kidMode.countdown"), "The countdown that runs", timeout: 45)
        try save("2-parent-running", plan)
        element("kidMode.done").tap()
        let tigID = try await manager.viewerID("Tig")

        // The child's own device: another one, paired as a viewer and bound to Tig, opens on the kids screens.
        try await manager.removeOtherDevices()
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Tig"], "The viewer picker")
        try await manager.bindOtherDevices(toViewer: "Tig")
        app.terminate()
        launch(clean: false)
        waitFor(app.buttons["kids.tab.home"], "The kids screens")
        try await countdown(seconds: 9 * 60, minutes: 30, tig: tigID, servers.paired)
        waitFor(element("kids.turnOff"), "The big countdown")
        try save("3-child-countdown", plan)

        // A film that goes on, with the last minute over it. The countdown is set before the film
        // starts: the device counts by the server's clock, not by what it hears while playing.
        try await countdown(seconds: 100, minutes: 30, tig: tigID, servers.paired)
        app.buttons["kids.tab.movies"].tap()
        waitFor(app.buttons["kids.poster.The Long Test"], "A film").tap()
        waitFor(app.buttons["kids.play"], "Play").tap()
        waitFor(app.otherElements.firstMatch, "The player")
        try await Task.sleep(for: .seconds(45))
        try save("4-film-last-minute", plan, wait: 0.5)

        // Zero: the film stops, and Lobby rests.
        let resting = app.staticTexts["Lobby is resting"]
        XCTAssertTrue(resting.waitForExistence(timeout: 120), "Lobby should rest at zero")
        try save("5-resting", plan)
    }
}
