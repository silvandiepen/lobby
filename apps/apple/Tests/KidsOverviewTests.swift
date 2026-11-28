// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit
import Testing

@testable import Lobby

/// What the kids overview's rows hold: what is new, newest first, across films, stories and albums.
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

    @Test func newIsTheNewestOfEverythingWithinTheWindow() {
        let entries = KidsOverview.new(
            titles: [film("Film", added: days(3))],
            books: [book("Old story", added: days(90)), book("New story", added: days(1))],
            albums: [album("Fresh album", added: days(10)), album("Old album", added: days(31))],
            now: now)
        #expect(entries.map(\.id) == ["story:New story", "title:Film", "album:Fresh album"])
    }

    @Test func aRowHoldsAtMostItsLengthAndSeeAllHoldsTheRest() {
        let books = (0..<20).map { book("b\($0)", added: days(Double($0) / 10)) }
        #expect(KidsOverview.new(titles: [], books: books, albums: [], now: now).count == KidsOverview.rowLength)
        #expect(KidsOverview.new(titles: [], books: books, albums: [], now: now, limit: nil).count == 20)
        #expect(KidsOverview.stories(books).count == KidsOverview.rowLength)
        #expect(KidsOverview.stories(books, limit: nil).count == 20)
    }

    @Test func nothingNewIsAnEmptyRow() {
        #expect(KidsOverview.new(titles: [], books: [book("b", added: days(400))], albums: [], now: now).isEmpty)
    }
}
