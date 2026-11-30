// SPDX-License-Identifier: MPL-2.0
import XCTest

final class KidsVideoDownloadUITests: LobbyUITestCase {
    func testAKidDownloadsAFilmAndFindsItOnHere() async throws {
        let servers = try TestServers.load()
        let manager = ManagerAPI(server: servers.paired)
        guard try await manager.setKids(["allowedGroupIds": try await manager.groupIDs()], ofViewer: "Kids") else {
            throw XCTSkip("This Lobby Server does not know kids viewers yet.")
        }
        addTeardownBlock {
            try await manager.removeOtherDevices()
            _ = try await manager.setKids(nil, ofViewer: "Kids")
        }
        launch()
        try await pair(with: servers)
        waitFor(app.buttons["profile.Kids"], "The viewer picker").tap()
        waitFor(app.buttons["kids.tab.movies"], "Kids Movies").tap()
        waitFor(app.buttons["kids.poster.Short Notice"], "A playable film").tap()
        waitFor(app.buttons["kids.download.Short Notice"], "Download for a kid").tap()
        let saved = app.staticTexts.matching(NSPredicate(format: "label == 'On Here'")).firstMatch
        waitFor(saved, "The film is downloaded", timeout: 60)
        waitFor(app.buttons["kids.back"], "Back to Kids Movies").tap()
        waitFor(app.buttons["kids.tab.onHere"], "On Here").tap()
        waitFor(app.buttons["kids.poster.Short Notice"], "The downloaded film in On Here")
    }
}
