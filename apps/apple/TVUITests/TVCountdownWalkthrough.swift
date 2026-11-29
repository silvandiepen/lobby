// SPDX-License-Identifier: MPL-2.0
import XCTest

/// "Turn off with countdown" on the Apple TV's kids screens: the big countdown, and the resting
/// screen at zero, with a screenshot of each. Not part of the automated suite: it skips unless
/// `build/kidcountdown-walkthrough.json` exists (see `UITests/KidCountdownWalkthrough.swift`).
@MainActor
final class TVCountdownWalkthrough: XCTestCase {
    private struct Plan: Decodable {
        var screenshots: String
    }

    let app = XCUIApplication()
    let remote = XCUIRemote.shared

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func plan(file: StaticString = #filePath) throws -> Plan {
        let json = URL(fileURLWithPath: "\(file)").deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "build/kidcountdown-walkthrough.json")
        guard let data = try? Data(contentsOf: json) else {
            throw XCTSkip("No build/kidcountdown-walkthrough.json: the walkthrough was not asked for.")
        }
        return try JSONDecoder().decode(Plan.self, from: data)
    }

    private func save(_ name: String, _ plan: Plan, wait seconds: Double = 2) async throws {
        try await Task.sleep(for: .seconds(seconds))
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: plan.screenshots).appending(path: "tv-\(name).png"))
    }

    private var focused: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @discardableResult
    private func reach(_ button: XCUIRemote.Button, tries: Int = 14, _ matches: (XCUIElement) -> Bool) -> Bool {
        for _ in 0..<tries {
            if focused.waitForExistence(timeout: 3), matches(focused) { return true }
            remote.press(button)
        }
        return matches(focused)
    }

    private func start(as viewer: String, _ server: TestServers.Paired) async throws {
        try await ManagerAPI(server: server).removeOtherDevices()
        app.terminate()
        app.launchArguments = ["-lobby-mute", "YES", "-lobby-namespace", "tv-countdown", "-lobby-reset", "YES"]
        app.launch()
        XCTAssertTrue(element("connect.enterAddress").waitForExistence(timeout: 20))
        reach(.down) { $0.identifier == "connect.enterAddress" }
        remote.press(.select)
        let field = element("connect.address")
        if !field.waitForExistence(timeout: 20) {
            // Enter Address was not the one that had the remote: look for it again.
            reach(.up) { $0.identifier == "connect.enterAddress" }
            remote.press(.select)
        }
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        reach(.up) { $0.identifier == "connect.address" }
        remote.press(.select)
        field.typeText(server.url.absoluteString)
        remote.press(.menu)
        XCTAssertTrue(element("connect.continue").waitForExistence(timeout: 10))
        reach(.down) { $0.identifier == "connect.continue" }
        remote.press(.select)
        XCTAssertTrue(element("connect.pair").waitForExistence(timeout: 20))
        reach(.up) { $0.identifier == "connect.pair" }
        remote.press(.select)
        let code = element("connect.code")
        XCTAssertTrue(code.waitForExistence(timeout: 20))
        try await ManagerAPI(server: server).approve(code: (code.value as? String ?? "").filter(\.isNumber))
        XCTAssertTrue(element("profile.\(viewer)").waitForExistence(timeout: 30))
        reach(.right) { $0.identifier == "profile.\(viewer)" }
        reach(.left) { $0.identifier == "profile.\(viewer)" }
        remote.press(.select)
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
        let tigID = try await manager.viewerID("Tig")
        try await start(as: "Tig", servers.paired)
        try await Task.sleep(for: .seconds(8))

        var request = URLRequest(url: servers.paired.url.appending(path: "v1/profiles/\(tigID)/kids/countdown"))
        request.httpMethod = "PUT"
        request.setValue("Bearer \(servers.paired.managerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["seconds": 150, "minutes": 30])
        let (_, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(element("kids.turnOff").waitForExistence(timeout: 20), "The big countdown")
        try await save("1-child-countdown", plan, wait: 2)
        let resting = app.staticTexts["Lobby is resting"]
        XCTAssertTrue(resting.waitForExistence(timeout: 180), "Lobby should rest at zero")
        try await save("2-resting", plan, wait: 2)
    }
}
