// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit
import Observation
import Testing

@testable import Lobby

/// Wake and Play on the TV: the TV's side of the held play (docs/decisions.md, "Wake and Play").
/// The sequence is: the TV wakes, Lobby opens, the live channel says a play waits, Lobby's own
/// "who is watching" may show, a viewer is chosen or not, and the play comes.
@MainActor
@Suite struct WakePlayOnTVTests {
    let test: TestApp

    init() throws {
        test = try TestApp(Household(.init(
            items: [Make.movie("up", title: "Up"), Make.movie("coco", title: "Coco")])))
    }

    private func play(as profile: String = "alex") -> PlayCommand {
        PlayCommand(itemId: "up", profileId: profile, startMs: 61_000, subtitleTrackId: "off")
    }

    @Test func aPlayThatWaitsKeepsWhoIsWatchingFromAsking() async throws {
        let app = try await test.launchPaired()
        // Lobby opened with nobody chosen: the picker is what would show.
        #expect(app.phase == .chooseProfile)
        app.heardOfRemotePlay(waiting: true)
        #expect(app.awaitsRemotePlay)
        app.heardOfRemotePlay(waiting: false)
        #expect(!app.awaitsRemotePlay)
    }

    @Test(.timeLimit(.minutes(1))) func theWaitingEndsOnItsOwnWithoutThePlayAndThePickerShows() async throws {
        let app = try await test.launchPaired()
        app.heardOfRemotePlay(waiting: true, for: .milliseconds(20))
        let ended = AsyncStream<Void> { updates in
            withObservationTracking {
                _ = app.awaitsRemotePlay
            } onChange: {
                updates.yield(())
                updates.finish()
            }
        }
        for await _ in ended { break }
        #expect(!app.awaitsRemotePlay)
        #expect(app.phase == .chooseProfile)
    }

    @Test func thePlayComesWhileWhoIsWatchingShowsAndPlaysAsThePhonesViewer() async throws {
        let app = try await test.launchPaired()
        #expect(app.phase == .chooseProfile)
        // The stand-in server has no film to stream, so the player may fail after it began; that
        // it began, as the phone's viewer, is what the TV owes the held play.
        _ = await app.playFromRemote(play())
        #expect(app.activeProfile?.id == "alex")
        #expect(app.phase == .library)
        #expect(app.player?.request.item.id == "up")
    }

    @Test func aViewerPickedByHandFirstStillGetsThePlayAsThePhonesViewer() async throws {
        // Lobby's own picker was answered by hand before the play came, with the other viewer.
        let app = try await test.launchPaired()
        let other = try #require(app.profiles.first { $0.id == "kids" })
        await app.selectProfile(other)
        #expect(app.phase == .library)
        // The stand-in server has no film to stream, so the player may fail after it began; that
        // it began, as the phone's viewer, is what the TV owes the held play.
        _ = await app.playFromRemote(play())
        #expect(app.activeProfile?.id == "alex")
        #expect(app.player?.request.item.id == "up")
    }
}
