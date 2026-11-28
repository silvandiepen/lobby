// SPDX-License-Identifier: MPL-2.0
import XCTest

/// The grown-up Music's For Kids place on iPhone and iPad, against the local test server with
/// folders marked for the children (`LOBBY_TEST_KIDS_MUSIC=1` or `build/test-kids-music` before
/// `Scripts/ui-test-server.sh start`), for looking at by eye. Skips unless
/// `build/kidsmusic-look.json` names a folder:
///
///     { "screenshots": "/absolute/folder" }
final class KidsMusicWalkthrough: LobbyUITestCase {
    private struct Plan: Decodable {
        var screenshots: String
    }

    func testForKidsOfTheMusic() async throws {
        let json = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "build/kidsmusic-look.json")
        guard let data = try? Data(contentsOf: json) else {
            throw XCTSkip("No build/kidsmusic-look.json: pictures of the kids music were not asked for.")
        }
        let plan = try JSONDecoder().decode(Plan.self, from: data)
        let servers = try TestServers.load()
        let folder = URL(filePath: plan.screenshots)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        var look = "dark"
        func shoot(_ name: String, after seconds: Double = 2) async throws {
            try await Task.sleep(for: .seconds(seconds))
            try XCUIScreen.main.screenshot().pngRepresentation
                .write(to: folder.appending(path: "\(isPad ? "ipad" : "iphone")-\(look)-\(name).png"))
        }

        XCUIDevice.shared.appearance = .dark
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Guest"], "The viewer picker").tap()
        if isPad {
            waitFor(app.staticTexts["sidebar.Music"].firstMatch, "Music in the sidebar", timeout: 30).tap()
        } else {
            waitFor(app.tabBars.buttons["Music"], "The Music tab", timeout: 30).tap()
        }

        for (name, appearance) in [("dark", XCUIDevice.Appearance.dark), ("light", .light)] {
            look = name
            XCUIDevice.shared.appearance = appearance
            // The front page has its For Kids shelf, with a way to all of it.
            waitFor(element("music.kids.shelf"), "The For Kids shelf on Music's home", timeout: 60)
            try await shoot("home", after: 3)

            if isPad {
                app.staticTexts["sidebar.For Kids"].firstMatch.tap()
            } else {
                waitFor(element("music.section.kids"), "The For Kids pill").tap()
            }
            waitFor(element("music.album.The Sleepy Fawn"), "The kids albums")
            waitFor(element("music.book.The Brave Little Teapot"), "The kids stories")
            XCTAssertFalse(element("music.album.Harbour Lights").exists, "A grown-up album is not in For Kids.")
            try await shoot("kids")

            waitFor(element("music.album.Pirates of Puddle Cove"), "A kids album").tap()
            waitFor(app.buttons["music.play"], "The album")
            try await shoot("kids-album")
            if isPad {
                app.staticTexts["sidebar.Music"].firstMatch.tap()
            } else {
                app.navigationBars.buttons.firstMatch.tap()
                app.navigationBars.buttons.firstMatch.tap()
            }
        }
    }
}
