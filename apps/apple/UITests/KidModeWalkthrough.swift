// SPDX-License-Identifier: MPL-2.0
import XCTest

/// Home's "Kids right now" row, the quick sheet and the long press in the viewer picker, with a
/// screenshot of each. Not part of the automated suite: it skips unless
/// `build/kidmode-walkthrough.json` exists.
///
///     { "screenshots": "/absolute/path" }
///
/// Against the test server of the scheme (`TestServers`): the test adds two kids viewers, "Tig"
/// and "Yeva", and an "Only listening" for Tig.
final class KidModeWalkthrough: LobbyUITestCase {
    private struct Plan: Decodable {
        var screenshots: String
    }

    private func plan(file: StaticString = #filePath) throws -> Plan {
        let json = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "build/kidmode-walkthrough.json")
        guard let data = try? Data(contentsOf: json) else {
            throw XCTSkip("No build/kidmode-walkthrough.json: the walkthrough was not asked for.")
        }
        return try JSONDecoder().decode(Plan.self, from: data)
    }

    private var prefix: String { app.windows.firstMatch.frame.width > 700 ? "ipad" : "iphone" }

    private func save(_ name: String, _ plan: Plan) throws {
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: plan.screenshots).appending(path: "\(prefix)-\(name).png"))
    }

    private func send(_ method: String, _ path: String, _ body: [String: Any], _ server: TestServers.Paired) async throws -> Data {
        var request = URLRequest(url: server.url.appending(path: "v1/\(path)"))
        request.httpMethod = method
        request.setValue("Bearer \(server.managerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        return data
    }

    private func seedKids(_ server: TestServers.Paired) async throws {
        let kids: [String: Any] = ["allowedGroupIds": [], "allowedCategoryIds": [], "allowedItemIds": [], "blockedItemIds": []]
        var tig = ""
        for (name, color) in [("Tig", "green"), ("Yeva", "pink")] {
            let data = try await send("POST", "profiles", ["name": name, "color": color, "kids": kids], server)
            if name == "Tig", let made = try JSONSerialization.jsonObject(with: data) as? [String: Any] { tig = made["id"] as? String ?? "" }
        }
        _ = try await send("PUT", "profiles/\(tig)/kids/override", ["mode": "listening", "minutes": 90], server)
    }

    private func status(_ identifier: String, contains text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        ).firstMatch
    }

    func testTheQuickModes() async throws {
        let plan = try plan()
        let servers = try TestServers.load()
        let manager = ManagerAPI(server: servers.paired)
        try await seedKids(servers.paired)
        try await manager.removeOtherDevices()
        app.launchArguments = ["-lobby-mute", "YES", "-lobby-namespace", "kidmode-shots", "-lobby-reset", "YES"]
        app.launch()
        typeAddress(servers.paired.url)
        waitFor(app.buttons["connect.pair"], "Pair").tap()
        try skipWithoutAKeychain(unless: "connect.code")
        let code = waitFor(element("connect.code"), "The pairing code")
        try await manager.approve(code: (code.value as? String ?? "").filter(\.isNumber), role: "manager")
        waitFor(app.buttons["profile.Alex"], "The viewer picker").tap()

        // Home: the row.
        waitFor(status("kidsNow.Tig", contains: "Only listening"), "The kids row")
        try save("1-home", plan)

        // The sheet from a card, and one tap on a mode.
        element("kidsNow.Tig").tap()
        waitFor(element("kidMode.status"), "The sheet")
        try save("2-sheet", plan)
        element("kidMode.Nothing").tap()
        waitFor(status("kidMode.status", contains: "Resting"), "The applied mode")
        try save("3-sheet-set", plan)
        element("kidMode.length.Until…").tap()
        waitFor(element("kidMode.until"), "The end time picker")
        try save("4-sheet-until", plan)
        element("kidMode.done").tap()
        waitFor(status("kidsNow.Tig", contains: "Resting"), "The updated kids row")
        try save("5-home-after", plan)

        // The long press in the viewer picker.
        app.buttons["profile.menu"].firstMatch.tap()
        let all = app.buttons["All Viewers…"].firstMatch
        waitFor(all, "All Viewers").tap()
        let tig = waitFor(app.buttons["profile.Tig"], "Tig in the picker")
        tig.press(forDuration: 1.2)
        waitFor(app.buttons["Kid Settings…"], "Kid Settings")
        try save("6-picker-menu", plan)
        waitFor(app.buttons["Kid Settings…"], "Kid Settings").tap()
        waitFor(element("kidMode.more"), "The basics")
        waitFor(element("kidMode.music"), "The loaded plan")
        try save("7-picker-sheet", plan)
    }
}
