// SPDX-License-Identifier: MPL-2.0
import XCTest

/// Audio plays where the viewer is: Play on an album's page and on a kids story's page starts it
/// and leaves the page, the bar shows what plays, the page's button turns to Pause, and only the
/// bar opens the full player. Against the local test server (`Scripts/ui-test-server.sh start`
/// with `build/test-kids-music`). `build/inplace-look.json` (`{ "screenshots": "/folder" }`)
/// also saves a picture of each state.
final class InPlaceUITests: LobbyUITestCase {
    private struct Plan: Decodable {
        var screenshots: String
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func shoot(_ name: String) async throws {
        let json = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "build/inplace-look.json")
        guard let data = try? Data(contentsOf: json), let plan = try? JSONDecoder().decode(Plan.self, from: data) else { return }
        let folder = URL(filePath: plan.screenshots)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await Task.sleep(for: .seconds(2))
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: folder.appending(path: "\(isPad ? "ipad" : "iphone")-\(name).png"))
    }

    func testAnAlbumPlaysOnItsPage() async throws {
        let servers = try TestServers.load()
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        XCUIDevice.shared.appearance = .dark
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Alex"], "The viewer picker").tap()
        if isPad {
            waitFor(app.staticTexts["sidebar.Music"].firstMatch, "Music in the sidebar", timeout: 30).tap()
        } else {
            waitFor(app.tabBars.buttons["Music"], "The Music tab", timeout: 30).tap()
        }
        waitFor(element("music.album.Harbour Lights"), "The album", timeout: 60).tap()
        let play = waitFor(app.buttons["music.play"], "Play on the album's page")
        XCTAssertEqual(play.label, "Play")
        play.tap()

        waitFor(element("music.mini"), "The mini player")
        XCTAssertTrue(app.buttons["music.play"].exists, "Still on the album's page.")
        XCTAssertFalse(element("music.player.title").exists, "Play must not open the full player.")
        XCTAssertTrue(app.buttons["music.play"].wait(for: \.label, toEqual: "Pause", timeout: 10), "Play turns to Pause.")
        try await shoot("album-playing")

        app.buttons["music.play"].tap()
        XCTAssertTrue(app.buttons["music.play"].wait(for: \.label, toEqual: "Resume", timeout: 5))
        XCTAssertFalse(element("music.player.title").exists)

        element("music.mini").tap()
        waitFor(element("music.player.title"), "The full player, from the mini player")
    }

    func testAKidsStoryPlaysOnItsPage() async throws {
        let servers = try TestServers.load()
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        XCUIDevice.shared.appearance = .dark
        let manager = ManagerAPI(server: servers.paired)
        guard try await manager.setKids([:], ofViewer: "Kids") else {
            throw XCTSkip("This Lobby Server does not know kids viewers yet.")
        }
        addTeardownBlock {
            try await manager.removeOtherDevices()
            _ = try await manager.setKids(nil, ofViewer: "Kids")
        }
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Kids"], "The viewer picker").tap()
        waitFor(app.buttons["kids.tab.stories"], "The kids screens", timeout: 60).tap()
        let title = "The Lighthouse Keeper's Cat"
        let stories = app.otherElements["kids.stories"].firstMatch
        let story = stories.buttons["kids.story.\(title)"].firstMatch
        waitFor(story, "A kids story", timeout: 90).tap()
        let play = waitFor(app.buttons["kids.story.play"], "The story's page")
        play.tap()

        if isPad {
            waitFor(element("kids.player.position"), "The inline position")
            XCTAssertFalse(element("kids.nowPlaying").exists)
        } else {
            waitFor(element("kids.nowPlaying"), "The kids bar")
        }
        XCTAssertFalse(element("kids.player").exists, "Playing a story must not open the player.")
        XCTAssertTrue(app.buttons["kids.story.play"].exists, "Still on the story's page.")
        let paused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH 'Pause'"), object: app.buttons["kids.story.play"])
        XCTAssertEqual(XCTWaiter().wait(for: [paused], timeout: 10), .completed, "Play turns to Pause.")
        try await shoot("kids-story-playing")

        play.tap()
        let playFromBeginning = waitFor(app.buttons["kids.story.playFromBeginning"], "Start from Beginning beside Resume")
        XCTAssertEqual(playFromBeginning.label, "Start from Beginning")
        if isPad {
            let position = element("kids.player.position")
            let timeBeforeDrag = position.value as? String
            position.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.1))
                .press(forDuration: 0.1, thenDragTo: position.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.1)))
            XCTAssertEqual(position.value as? String, timeBeforeDrag, "Dragging the timeline must not seek.")
        }
        XCTAssertTrue(play.wait(for: \.label, toEqual: "Resume \(title)", timeout: 5))
        playFromBeginning.tap()
        XCTAssertTrue(play.wait(for: \.label, toEqual: "Pause \(title)", timeout: 5))
        XCTAssertFalse(element("kids.player").exists)

        if !isPad {
            element("kids.nowPlaying").tap()
            waitFor(element("kids.player"), "The kids player, from the bar")
            waitFor(app.buttons["kids.player.playFromBeginning"], "Restart in the full player")
        }
        XCTAssertFalse(app.sliders.firstMatch.exists, "The Kids timeline must not be a slider.")
        waitFor(app.buttons["kids.player.sleep"], "The sleep timer stays with playback")
    }

    // MARK: The full players in both orientations

    /// Every control of the full player is on the screen, in both orientations: nothing hangs
    /// below the picture. With `build/inplace-look.json`, a picture of each.
    func testTheFullPlayerShowsItsControlsInEveryOrientation() async throws {
        let servers = try TestServers.load()
        XCUIDevice.shared.appearance = .dark
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Alex"], "The viewer picker").tap()
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            waitFor(app.staticTexts["sidebar.Music"].firstMatch, "Music in the sidebar", timeout: 30).tap()
        } else {
            waitFor(app.tabBars.buttons["Music"], "The Music tab", timeout: 30).tap()
        }
        waitFor(element("music.album.Harbour Lights"), "The album", timeout: 60).tap()
        waitFor(app.buttons["music.play"], "Play").tap()
        waitFor(element("music.mini"), "The mini player").tap()
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            XCUIDevice.shared.orientation = orientation
            try await Task.sleep(for: .seconds(1))
            let window = app.windows.firstMatch.frame
            for id in ["music.player.play", "music.player.shuffle", "music.player.repeat"] {
                let control = waitFor(app.buttons[id], "\(id) in \(name)")
                XCTAssertTrue(window.contains(control.frame), "\(id) is not on the screen in \(name): \(control.frame) in \(window)")
            }
            XCTAssertTrue(app.sliders.firstMatch.exists, "The position is missing in \(name).")
            XCTAssertTrue(window.contains(app.sliders.firstMatch.frame), "The position is off the screen in \(name).")
            try await shoot("player-\(name)")
        }
    }

    func testTheKidsPlayerShowsItsControlsInEveryOrientation() async throws {
        let servers = try TestServers.load()
        XCUIDevice.shared.appearance = .dark
        let manager = ManagerAPI(server: servers.paired)
        guard try await manager.setKids([:], ofViewer: "Kids") else {
            throw XCTSkip("This Lobby Server does not know kids viewers yet.")
        }
        addTeardownBlock {
            try await manager.removeOtherDevices()
            _ = try await manager.setKids(nil, ofViewer: "Kids")
        }
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Kids"], "The viewer picker").tap()
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        waitFor(app.buttons["kids.tab.stories"], "The kids screens", timeout: 60).tap()
        let story = app.otherElements["kids.stories"].firstMatch.buttons["kids.story.The Lighthouse Keeper's Cat"].firstMatch
        waitFor(story, "A kids story", timeout: 90).tap()
        waitFor(app.buttons["kids.story.play"], "The story's page").tap()
        if !isPad { waitFor(element("kids.nowPlaying"), "The kids bar").tap() }
        let controls = isPad
            ? ["kids.story.play", "kids.story.playFromBeginning", "kids.player.back", "kids.player.sleep"]
            : ["kids.player.play", "kids.player.playFromBeginning", "kids.player.back", "kids.player.close", "kids.player.sleep"]
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            XCUIDevice.shared.orientation = orientation
            try await Task.sleep(for: .seconds(1))
            let window = app.windows.firstMatch.frame
            for id in controls {
                waitFor(app.buttons[id].firstMatch, "\(id) in \(name)")
                // The bar under the player has a play button of its own: the last is the player's.
                let control = app.buttons.matching(identifier: id).allElementsBoundByIndex.last!
                XCTAssertTrue(window.contains(control.frame), "\(id) is not on the screen in \(name): \(control.frame) in \(window)")
            }
            try await shoot("kids-player-\(name)")
        }
    }

    // MARK: The kids overview

    /// The kids Home has its rows (New, Stories, Albums, each with See all), and in Only listening
    /// only the sound. With `build/inplace-look.json`, a picture of each.
    func testTheKidsOverviewHasItsRows() async throws {
        let servers = try TestServers.load()
        XCUIDevice.shared.appearance = .dark
        let manager = ManagerAPI(server: servers.paired)
        guard try await manager.setKids([:], ofViewer: "Kids") else {
            throw XCTSkip("This Lobby Server does not know kids viewers yet.")
        }
        addTeardownBlock {
            try await manager.removeOtherDevices()
            _ = try await manager.setKids(nil, ofViewer: "Kids")
        }
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        for (mode, prefix) in [("everything", "overview"), ("listening", "overview-listening")] {
            try await manager.setKidsMode(mode, ofViewer: "Kids")
            try await manager.removeOtherDevices()
            launch()
            try await pair(with: servers)
            waitFor(app.buttons["profile.Kids"], "The viewer picker").tap()
            if mode == "everything" {
                waitFor(app.buttons["kids.tab.home"], "The kids Home", timeout: 60)
                waitFor(element("kids.row.Stories"), "The Stories row", timeout: 60)
                try await shoot(prefix)
                XCTAssertTrue(element("kids.row.Albums").exists || scrolledToExists("kids.row.Albums"), "The Albums row")
                try await shoot("\(prefix)-more")
                // See all opens a grid of the same big tiles.
                let seeAll = scrolledToButton("kids.seeAll.Stories")
                seeAll.tap()
                waitFor(element("kids.listing.stories"), "The stories grid")
                waitFor(element("kids.story.The Brave Little Teapot"), "A story in the grid")
                try await shoot("\(prefix)-see-all")
            } else {
                waitFor(element("kids.listening"), "Time to listen", timeout: 60)
                XCTAssertFalse(app.buttons["kids.tab.movies"].exists, "No films in Only listening.")
                try await shoot(prefix)
            }
        }
    }

    private func scrolledToExists(_ id: String) -> Bool {
        for _ in 0..<6 where !element(id).exists { app.swipeUp(velocity: .slow) }
        return element(id).exists
    }

    private func scrolledToButton(_ id: String) -> XCUIElement {
        let button = app.buttons[id].firstMatch
        for _ in 0..<8 where !button.exists || !button.isHittable { app.swipeDown(velocity: .slow) }
        for _ in 0..<8 where !button.exists || !button.isHittable { app.swipeUp(velocity: .slow) }
        return button
    }
}
