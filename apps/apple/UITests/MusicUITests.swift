// SPDX-License-Identifier: MPL-2.0
import XCTest

/// Music against the local Lobby Server and its invented library (`tools/music-sample`): an
/// album plays, keeps playing with the app in the background, and is in the mini player when
/// the app comes back, from where the full player opens.
final class MusicUITests: LobbyUITestCase {
    func testArtistDetailStaysBesideTheSidebarOnIPad() async throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("Requires the iPad sidebar.") }
        let servers = try TestServers.load()
        XCUIDevice.shared.orientation = .landscapeLeft
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Alex"], "The viewer picker").tap()
        let sidebar = app.staticTexts["sidebar.Artists"].firstMatch
        waitFor(sidebar, "Artists in the sidebar", timeout: 45).tap()
        waitFor(element("music.artist.The Paper Lanterns"), "The sample artist").tap()

        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            let side = waitFor(sidebar, "The sidebar beside the artist")
            let title = waitFor(app.staticTexts["music.artistPage.title"], "The artist title")
            let album = waitFor(element("music.artistPage.album.Harbour Lights"), "The artist's album")
            let window = app.windows.firstMatch.frame
            for item in [title, album] {
                XCTAssertGreaterThanOrEqual(item.frame.minX, side.frame.maxX, "The sidebar overlaps the artist page.")
                XCTAssertLessThanOrEqual(item.frame.maxX, window.maxX, "The artist page overflows the window.")
            }
        }
    }

    func testAnAlbumPlaysOnInTheBackgroundAndWaitsInTheMiniPlayer() async throws {
        let servers = try TestServers.load()
        launch()
        try await pair(with: servers)
        // Guest: what is played here stays off the shelves the other tests look at.
        waitFor(app.buttons["profile.Guest"], "The viewer picker").tap()

        if UIDevice.current.userInterfaceIdiom == .pad {
            waitFor(app.staticTexts["sidebar.Music"].firstMatch, "Music in the sidebar", timeout: 30).tap()
        } else {
            waitFor(app.tabBars.buttons["Music"], "The Music tab", timeout: 30).tap()
        }
        waitFor(element("music.album.Harbour Lights"), "The album on Music's home").tap()
        waitFor(app.buttons["music.play"], "The album's Play").tap()

        let mini = waitFor(element("music.mini"), "The mini player")
        XCTAssertTrue(mini.label.contains("Low Tide Signal"), "The mini player should name the first song, not \(mini.label).")
        let toggle = waitFor(app.buttons["music.mini.play"], "Play and pause in the mini player")
        XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Pause", timeout: 15), "The song should be playing.")

        // Home: the sound goes on, so the system keeps the app running instead of suspending it.
        XCUIDevice.shared.press(.home)
        try await Task.sleep(for: .seconds(4))
        XCTAssertEqual(app.state, .runningBackground, "With music playing the app keeps running in the background.")

        app.activate()
        XCTAssertTrue(waitFor(element("music.mini"), "The mini player after coming back").exists)
        XCTAssertEqual(app.buttons["music.mini.play"].label, "Pause", "It should still be playing.")

        // The full player, and the music paused from it.
        element("music.mini").tap()
        let title = waitFor(element("music.player.title"), "The full player")
        XCTAssertEqual(title.label, "Low Tide Signal")
        waitFor(app.buttons["music.player.play"], "Pause in the full player").tap()
        XCTAssertTrue(app.buttons["music.player.play"].wait(for: \.label, toEqual: "Play", timeout: 5))
        app.buttons["music.player.close"].tap()
        XCTAssertEqual(waitFor(app.buttons["music.mini.play"], "The mini player again").label, "Play")
    }
}
