// SPDX-License-Identifier: MPL-2.0
import Foundation
import Testing
@testable import LobbyKit

@Suite struct MusicBrowseTests {
    private let now = Date(timeIntervalSince1970: 0)
    private let file = MusicFile(revision: "test", sizeBytes: 1, container: "mp3", codec: "mp3")

    @Test func combinesReleaseYearAndGenreOnTheSameItem() {
        let album = MusicAlbum(
            id: "album", title: "Hip-hop album", artistCredit: "Artist", artistIds: [],
            year: 1995, genres: ["HIP-HOP/RAP"], trackCount: 3, durationMs: 3, addedAt: now)
        let library = MusicCatalogue(albums: [album], tracks: [
            track("album-tags", album: album.id),
            track("different-genre", album: album.id, genres: ["Jazz"]),
            track("different-year", album: album.id, year: 2000),
            track("east-coast", year: 1990, genres: ["East Coast Hip-Hop"]),
            track("wrong-decade", year: 1989, genres: ["Rap"]),
            track("rap-rock", year: 1999, genres: ["Rap Rock"]),
            track("unknown-year", genres: ["Hip Hop"]),
            track("unavailable", year: 1998, genres: ["Rap"], available: false),
            track("audiobook", year: 1999, genres: ["Hip Hop"], book: "book"),
        ])
        let preset = library.browse(.preset(.hipHop90s))
        #expect(preset.songs.map(\.id) == ["album-tags", "east-coast"])
        #expect(preset.albums.map(\.id) == ["album"])
        #expect(library.browse(.genre("Hip Hop")).songs.map(\.id) ==
                ["album-tags", "different-year", "unknown-year", "wrong-decade"])
        #expect(library.browse(.decade(1990)).songs.map(\.id) ==
                ["album-tags", "different-genre", "east-coast", "rap-rock"])
    }

    @Test func listsEachTagAndDecadeOnceAndOmitsBookMetadata() {
        let library = MusicCatalogue(tracks: [
            track("first", year: 1990, genres: ["Hip Hop", "R&B"]),
            track("second", year: 1999, genres: ["Hip-Hop/Rap", "Rhythm and Blues", " "]),
            track("third", year: 2024, genres: ["Soul"]),
            track("story", year: 1984, genres: ["Spoken Word"], book: "book"),
        ])
        #expect(library.browseOptions.genres == ["Hip-Hop", "R&B", "Soul"])
        #expect(library.browseOptions.decades == [2020, 1990])
        #expect(library.browse(.genre("R&B")).songs.map(\.id) == ["first", "second"])
    }

    private func track(
        _ id: String, album: String? = nil, year: Int? = nil, genres: [String] = [],
        available: Bool = true, book: String? = nil
    ) -> MusicTrack {
        MusicTrack(
            id: id, title: id, artistCredit: "Artist", albumId: album, bookId: book, year: year,
            genres: genres, durationMs: 1, addedAt: now, available: available, file: file)
    }
}
