// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit

/// One tile of the kids overview's mixed rows: a film or series, a story, or an album.
struct KidsEntry: Identifiable, Equatable {
    enum Kind: Equatable {
        case title(Item)
        case story(MusicBook)
        case album(MusicAlbum)
    }

    var kind: Kind
    var addedAt: Date

    var id: String {
        switch kind {
        case .title(let item): "title:\(item.id)"
        case .story(let book): "story:\(book.id)"
        case .album(let album): "album:\(album.id)"
        }
    }
}

/// What the kids overview is made of. Everything it is given is already what the child may see:
/// the films from the child's library, the music from the catalogue the server filtered for them.
enum KidsOverview {
    /// "New" is what was added within this many days.
    static let newDays = 30
    /// A row shows this many; "See all" shows the rest.
    static let rowLength = 12

    /// Prefer titles outside the hero, but still give a small video library its new row.
    static func newVideos(in library: KidsLibrary) -> [KidsEntry] {
        let videos: [Item]
        if !library.new.isEmpty {
            videos = library.new
        } else if !library.home.isEmpty {
            videos = library.home
        } else {
            videos = (library.movies + library.series).sorted { ($0.addedAt, $1.id) > ($1.addedAt, $0.id) }
        }
        return videos.map { KidsEntry(kind: .title($0), addedAt: $0.addedAt) }
    }

    /// Albums and stories added in the last `days` days, newest first.
    static func newAudio(
        books: [MusicBook], albums: [MusicAlbum], now: Date = .now, days: Int = newDays, limit: Int? = rowLength
    ) -> [KidsEntry] {
        let since = now.addingTimeInterval(-Double(days) * 86_400)
        let entries = books.filter { $0.addedAt >= since }.map { KidsEntry(kind: .story($0), addedAt: $0.addedAt) }
            + albums.filter { $0.addedAt >= since }.map { KidsEntry(kind: .album($0), addedAt: $0.addedAt) }
        let sorted = entries.sorted { ($0.addedAt, $1.id) > ($1.addedAt, $0.id) }
        return limit.map { Array(sorted.prefix($0)) } ?? sorted
    }

    static func stories(_ books: [MusicBook], limit: Int? = rowLength) -> [KidsEntry] {
        let entries = books.map { KidsEntry(kind: .story($0), addedAt: $0.addedAt) }
        return limit.map { Array(entries.prefix($0)) } ?? entries
    }

    static func albums(_ albums: [MusicAlbum], limit: Int? = rowLength) -> [KidsEntry] {
        let entries = albums.map { KidsEntry(kind: .album($0), addedAt: $0.addedAt) }
        return limit.map { Array(entries.prefix($0)) } ?? entries
    }
}
