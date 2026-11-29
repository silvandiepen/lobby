// SPDX-License-Identifier: MPL-2.0
import Foundation
import Testing

@testable import LobbyKit

/// The music of the folders marked for the children: the grown-up Music's "For Kids" section and
/// what a child hears by default (D-073).
@Suite struct KidsMusicTests {
    private let added = Date(timeIntervalSince1970: 1_800_000_000)

    private func album(_ id: String, _ title: String, kids: Bool?) -> MusicAlbum {
        MusicAlbum(id: id, title: title, artistCredit: "Band", artistIds: ["a"], trackCount: 1, durationMs: 60_000, addedAt: added, kids: kids)
    }

    private func track(_ id: String, album: String? = nil, book: String? = nil, kids: Bool?, sourceID: String? = nil) -> MusicTrack {
        MusicTrack(
            id: id, title: id, artistCredit: "Band", albumId: album, bookId: book, durationMs: 60_000, addedAt: added,
            file: MusicFile(revision: "r", sizeBytes: 1, container: "mp3", codec: "mp3"), kids: kids, sourceId: sourceID)
    }

    private func book(_ id: String, _ title: String, kids: Bool?) -> MusicBook {
        MusicBook(id: id, title: title, durationMs: 60_000, addedAt: added, parts: [.init(trackId: "\(id)-1", startMs: 0, durationMs: 60_000)], kids: kids)
    }

    private var catalogue: MusicCatalogue {
        MusicCatalogue(
            artists: [MusicArtist(id: "a", name: "Band", addedAt: added)],
            albums: [album("bambi", "Bambi", kids: true), album("opera", "Opera", kids: false), album("old", "Old", kids: nil)],
            tracks: [
                track("t1", album: "bambi", kids: true), track("t2", album: "opera", kids: false), track("t3", album: "old", kids: nil),
                track("loose", kids: true), track("peter-1", book: "peter", kids: true), track("matilda-1", book: "matilda", kids: false),
            ],
            books: [book("peter", "Peter Pan", kids: true), book("matilda", "Matilda", kids: false)])
    }

    @Test func theSectionHoldsOnlyWhatIsFromMarkedFolders() {
        #expect(catalogue.kidsAlbums.map(\.title) == ["Bambi"])
        #expect(catalogue.kidsBooks.map(\.title) == ["Peter Pan"])
        // A book's files are no songs.
        #expect(catalogue.kidsSongs.map(\.id) == ["loose", "t1"])
        #expect(catalogue.hasKidsMusic)
    }

    @Test func aServerFromBeforeMarksIsNeverKids() {
        let plain = MusicCatalogue(albums: [album("a", "A", kids: nil)], tracks: [track("t", album: "a", kids: nil)], books: [book("b", "B", kids: nil)])
        #expect(!plain.hasKidsMusic)
        #expect(plain.kidsAlbums.isEmpty && plain.kidsBooks.isEmpty && plain.kidsSongs.isEmpty)
    }

    @Test func aChildHearsOnlyTheMarkedMusic() {
        let kids = catalogue.forKids
        #expect(kids.sortedAlbums.map(\.title) == ["Bambi"])
        #expect(kids.sortedBooks.map(\.title) == ["Peter Pan"])
        #expect(Set(kids.tracks.keys) == ["t1", "loose", "peter-1"])
        // Their artists stay, so the pages of the kept albums still have names.
        #expect(kids.artists["a"] != nil)
    }

    @Test func explicitFoldersLimitMixedAlbumsAndOlderTracks() {
        let library = MusicCatalogue(
            albums: [album("mixed", "Mixed", kids: false)],
            tracks: [
                track("allowed", album: "mixed", kids: false, sourceID: "selected"),
                track("excluded", album: "mixed", kids: true, sourceID: "other"),
                track("old", album: "mixed", kids: true),
                track("story-1", book: "story", kids: false, sourceID: "selected"),
            ],
            books: [book("story", "Story", kids: false)])
        let scoped = library.limited(toMusicSources: ["selected"])
        #expect(scoped.tracks(ofAlbum: "mixed").map(\.id) == ["allowed"])
        #expect(scoped.albums["mixed"]?.trackCount == 1)
        #expect(scoped.books["story"] != nil)
        #expect(library.limited(toMusicSources: []).isEmpty)
    }

    @Test func theRuleForWhatAChildHears() {
        let marked = [KidsMusicLibrary(id: "m", name: "Music", kids: true), KidsMusicLibrary(id: "s", name: "Stories", kids: false)]
        let none = [KidsMusicLibrary(id: "m", name: "Music"), KidsMusicLibrary(id: "s", name: "Stories", kids: false)]
        // Marked folders, nothing chosen by hand: only those.
        #expect(KidsMusicLibrary.hearsOnlyKidsMusic(chosen: nil, libraries: marked))
        // No marked folder at all: everything, as before.
        #expect(!KidsMusicLibrary.hearsOnlyKidsMusic(chosen: nil, libraries: none))
        #expect(!KidsMusicLibrary.hearsOnlyKidsMusic(chosen: nil, libraries: []))
        // A grown-up's own choice wins.
        #expect(!KidsMusicLibrary.hearsOnlyKidsMusic(chosen: ["s"], libraries: marked))
        #expect(!KidsMusicLibrary.hearsOnlyKidsMusic(chosen: [], libraries: marked))
    }

    @Test func theFlagComesFromTheServerAndMayBeMissing() throws {
        let decoder = LobbyJSON.decoder()
        let marked = try decoder.decode(KidsMusicLibrary.self, from: Data(#"{"id":"m","name":"Music","hint":"music","kids":true}"#.utf8))
        #expect(marked.isForKids)
        let old = try decoder.decode(KidsMusicLibrary.self, from: Data(#"{"id":"m","name":"Music","hint":"music"}"#.utf8))
        #expect(!old.isForKids)
    }
}
