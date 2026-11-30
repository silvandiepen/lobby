// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit
import Testing
@testable import Lobby

@Suite struct AlbumTrackTitleTests {
    @Test func removesOnlyARecognizedAlbumPrefix() {
        let now = Date(timeIntervalSince1970: 0)
        let album = MusicAlbum(
            id: "album", title: "4.21.....The Day After", artistCredit: "Method Man", artistIds: [],
            year: 2006, trackCount: 20, durationMs: 1000, addedAt: now)
        func track(_ title: String) -> MusicTrack {
            MusicTrack(
                id: "track", title: title, artistCredit: "Method Man", albumId: album.id, track: 8, durationMs: 1000,
                addedAt: now, file: MusicFile(revision: "1", sizeBytes: 1, container: "mp3", codec: "mp3"))
        }
        #expect(album.displayTitle(for: track("8.Method Man (2006) - 4.21.....The Day After - 4-20 feat. Streetlife")) ==
                "4-20 feat. Streetlife")
        #expect(album.displayTitle(for: track("08 - method man – 4.21.....The Day After — Intro")) == "Intro")
        #expect(album.displayTitle(for: track("8. Method Man (2007) - 4.21.....The Day After - Intro")) ==
                "8. Method Man (2007) - 4.21.....The Day After - Intro")
        #expect(album.displayTitle(for: track("4-20 feat. Streetlife")) == "4-20 feat. Streetlife")
    }
}
