// SPDX-License-Identifier: MPL-2.0
import Foundation
import Testing
import LobbyKit

@Suite struct MusicArtistDirectoryTests {
    private let now = Date(timeIntervalSince1970: 0)

    @Test func groupsBySortNameAndSearchesDisplayNamesWithoutAccents() {
        let library = MusicCatalogue(artists: [
            artist("beatles", "The Beatles", "beatles"),
            artist("elise", "Élise Varga", "élise varga"),
            artist("eagle", "Eagle"),
            artist("tokyo", "東京事変"),
            artist("numbers", "2Pac"),
            artist("symbols", "!!!"),
        ])
        let directory = library.artistDirectory()

        #expect(Set(directory.sections.map(\.letter)) == ["B", "E", "東", "#"])
        #expect(directory.sections.last?.letter == "#")
        #expect(ids(directory.sections(matching: "  VARga   elise ", startingWith: "E")) == ["elise"])
        #expect(ids(directory.sections(matching: "the beat", startingWith: "B")) == ["beatles"])
        #expect(directory.sections(matching: "the beat", startingWith: "E").isEmpty)
        #expect(Set(ids(directory.sections(matching: "", startingWith: "#"))) == ["numbers", "symbols"])
    }

    @Test func filtersByAlbumAndTrackCreditsWithoutAddingGuestsOnOtherTracks() {
        let album = MusicAlbum(
            id: "release", title: "Release", artistCredit: "Band", artistIds: ["band"],
            year: 1994, genres: ["Hip-Hop"], trackCount: 2, durationMs: 2,
            coverId: "album-art", addedAt: now)
        let library = MusicCatalogue(
            artists: [artist("band", "Band"), artist("guest", "Guest"), artist("jazz", "Jazz Guest"), artist("solo", "Solo")],
            albums: [album],
            tracks: [
                song("first", artistID: "guest", albumID: album.id, genres: ["Rap"]),
                song("second", artistID: "jazz", albumID: album.id, genres: ["Jazz"]),
                song("loose", artistID: "solo", genres: ["Rap"], coverID: "solo-art"),
            ])
        let directory = library.artistDirectory(filter: .preset(.hipHop90s))
        let matches = directory.sections.flatMap(\.entries)
        #expect(matches.map(\.id) == ["band", "guest", "solo"])
        #expect(matches.map(\.coverID) == ["album-art", "album-art", "solo-art"])
        #expect(ids(directory.sections(matching: "guest", startingWith: nil)) == ["guest"])
        #expect(ids(library.artistDirectory(filter: .decade(1980)).sections).isEmpty)
    }

    private func artist(_ id: String, _ name: String, _ sortName: String? = nil) -> MusicArtist {
        MusicArtist(id: id, name: name, sortName: sortName, addedAt: now)
    }

    private func song(
        _ id: String, artistID: String, albumID: String? = nil, genres: [String], coverID: String? = nil
    ) -> MusicTrack {
        MusicTrack(
            id: id, title: id, artistCredit: artistID, artistIds: [artistID], albumId: albumID,
            year: 1994, genres: genres, durationMs: 1, coverId: coverID, addedAt: now,
            file: MusicFile(revision: "test", sizeBytes: 1, container: "mp3", codec: "mp3"))
    }

    private func ids(_ sections: [MusicArtistDirectory.Section]) -> [String] {
        sections.flatMap { $0.entries.map(\.id) }
    }
}
