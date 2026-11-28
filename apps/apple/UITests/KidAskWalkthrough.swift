// SPDX-License-Identifier: MPL-2.0
import XCTest

/// A resting child's way to ask: the resting page with its "Ask" button, the waiting page, and
/// "Not now" once a grown-up said no (D-075). Not part of the automated suite: it skips unless
/// `build/kidask-walkthrough.json` exists.
///
///     { "screenshots": "/absolute/path" }
///
/// Against the test server of the scheme (`TestServers`): the test adds a kids viewer "Robin"
/// whose plan is Nothing, and a grown-up "Mum".
final class KidAskWalkthrough: LobbyUITestCase {
    private struct Plan: Decodable {
        var screenshots: String
    }

    private func plan(file: StaticString = #filePath) throws -> Plan {
        let json = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "build/kidask-walkthrough.json")
        guard let data = try? Data(contentsOf: json) else {
            throw XCTSkip("No build/kidask-walkthrough.json: the walkthrough was not asked for.")
        }
        return try JSONDecoder().decode(Plan.self, from: data)
    }

    private var prefix: String { app.windows.firstMatch.frame.width > 700 ? "ipad" : "iphone" }

    private func save(_ name: String, _ plan: Plan) throws {
        _ = app.staticTexts["never"].waitForExistence(timeout: 1.5)
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: plan.screenshots).appending(path: "\(prefix)-\(name).png"))
    }

    private func send(_ method: String, _ path: String, _ body: [String: Any]?, _ server: TestServers.Paired) async throws -> Data {
        var request = URLRequest(url: server.url.appending(path: "v1/\(path)"))
        request.httpMethod = method
        request.setValue("Bearer \(server.managerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, _) = try await URLSession.shared.data(for: request)
        return data
    }

    func testAskingFromRest() async throws {
        let plan = try plan()
        let servers = try TestServers.load()
        let server = servers.paired
        let manager = ManagerAPI(server: server)
        let kids: [String: Any] = ["allowedGroupIds": [], "allowedCategoryIds": [], "allowedItemIds": [], "blockedItemIds": []]
        let made = try await send("POST", "profiles", ["name": "Robin", "color": "green", "kids": kids], server)
        let robin = (try JSONSerialization.jsonObject(with: made) as? [String: Any])?["id"] as? String ?? ""
        _ = try await send("PUT", "profiles/\(robin)/kids/plan", ["plan": ["music": true, "defaultMode": "nothing"]], server)
        try await manager.removeOtherDevices()
        app.launchArguments = ["-lobby-mute", "YES", "-lobby-namespace", "kidask-shots", "-lobby-reset", "YES"]
        app.launch()
        typeAddress(server.url)
        waitFor(app.buttons["connect.pair"], "Pair").tap()
        try skipWithoutAKeychain(unless: "connect.code")
        let code = waitFor(element("connect.code"), "The pairing code")
        try await manager.approve(code: (code.value as? String ?? "").filter(\.isNumber), role: "manager")
        waitFor(app.buttons["profile.Robin"], "The viewer picker").tap()

        let ask = waitFor(element("kids-ask-from-rest"), "The Ask button")
        sleep(2)
        try save("1-resting", plan)
        ask.tap()
        waitFor(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Asking'")).firstMatch, "Asking")
        try save("2-waiting", plan)

        // A grown-up says no.
        let waiting = try JSONSerialization.jsonObject(with: try await send("GET", "kids/requests", nil, server)) as? [String: Any]
        let id = ((waiting?["requests"] as? [[String: Any]])?.first)?["id"] as? String ?? ""
        XCTAssertFalse(id.isEmpty, "The question reached the grown-ups")
        _ = try await send("POST", "kids/requests/\(id)/answer", ["answer": "no"], server)
        waitFor(app.staticTexts["Not now. Maybe later!"], "Not now")
        try save("3-not-now", plan)
    }
}
