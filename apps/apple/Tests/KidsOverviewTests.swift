// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit
import Testing

@testable import Lobby

/// What the separate Kids video and listening shelves hold.
@Suite struct KidsOverviewTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func days(_ ago: Double) -> Date { now.addingTimeInterval(-ago * 86_400) }

    private func film(_ id: String, added: Date) -> Item {
        Item(id: id, kind: .movie, title: id, addedAt: added)
    }

    private func book(_ id: String, added: Date) -> MusicBook {
        MusicBook(
            id: id, title: id, narrators: [], durationMs: 60_000, addedAt: added,
            parts: [.init(trackId: "t-\(id)", startMs: 0, durationMs: 60_000)])
    }

    private func album(_ id: String, added: Date) -> MusicAlbum {
        MusicAlbum(id: id, title: id, artistCredit: "A", artistIds: [], trackCount: 1, durationMs: 60_000, addedAt: added)
    }

    @Test func newAudioContainsOnlyRecentStoriesAndAlbums() {
        let entries = KidsOverview.newAudio(
            books: [book("Old story", added: days(90)), book("New story", added: days(1))],
            albums: [album("Fresh album", added: days(10)), album("Old album", added: days(31))],
            now: now)
        #expect(entries.map(\.id) == ["story:New story", "album:Fresh album"])
    }

    @Test func aSmallVideoLibraryStillHasANewRow() {
        var library = KidsLibrary()
        library.home = [film("Hero film", added: days(1))]
        #expect(KidsOverview.newVideos(in: library).map(\.id) == ["title:Hero film"])

        library.new = [film("Off the hero", added: days(2))]
        #expect(KidsOverview.newVideos(in: library).map(\.id) == ["title:Off the hero"])

        library.new = []
        library.home = []
        library.movies = [film("Already started", added: days(1))]
        #expect(KidsOverview.newVideos(in: library).map(\.id) == ["title:Already started"])
    }

    @Test func aRowHoldsAtMostItsLengthAndSeeAllHoldsTheRest() {
        let books = (0..<20).map { book("b\($0)", added: days(Double($0) / 10)) }
        #expect(KidsOverview.newAudio(books: books, albums: [], now: now).count == KidsOverview.rowLength)
        #expect(KidsOverview.newAudio(books: books, albums: [], now: now, limit: nil).count == 20)
        #expect(KidsOverview.stories(books).count == KidsOverview.rowLength)
        #expect(KidsOverview.stories(books, limit: nil).count == 20)
    }

    @Test func nothingNewIsAnEmptyRow() {
        #expect(KidsOverview.newAudio(books: [book("b", added: days(400))], albums: [], now: now).isEmpty)
    }
}
