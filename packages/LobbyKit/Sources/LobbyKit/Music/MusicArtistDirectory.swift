// SPDX-License-Identifier: MPL-2.0
import Foundation

/// The local Artists page, using the sort names and credits in the visible catalogue.
public struct MusicArtistDirectory: Sendable {
    public struct Entry: Identifiable, Sendable {
        public let artist: MusicArtist
        public let coverID: String?
        public var id: String { artist.id }
    }

    public struct Section: Identifiable, Sendable {
        public let letter: String
        public let entries: [Entry]
        public var id: String { letter }
    }

    public let sections: [Section]

    public func sections(matching query: String, startingWith letter: String?) -> [Section] {
        let words = MusicCatalogue.fold(query).split(whereSeparator: \.isWhitespace)
        let selected = letter.map { letter in sections.filter { $0.letter == letter } } ?? sections
        guard !words.isEmpty else { return selected }
        return selected.compactMap { section in
            let matches = section.entries.filter { entry in
                let name = MusicCatalogue.fold(entry.artist.name)
                let sortName = MusicCatalogue.fold(entry.artist.sortName)
                return words.allSatisfy { name.contains($0) || sortName.contains($0) }
            }
            return matches.isEmpty ? nil : Section(letter: section.letter, entries: matches)
        }
    }

    fileprivate static func letter(for artist: MusicArtist) -> String {
        let sortName = artist.sortName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let initial = MusicCatalogue.fold(sortName.isEmpty ? artist.name : sortName).first,
              initial.isLetter else { return "#" }
        return initial.uppercased()
    }
}

extension MusicCatalogue {
    public func artistDirectory(filter: MusicBrowseFilter? = nil) -> MusicArtistDirectory {
        let selected = filter.map { browse($0) }
        let releases = selected?.albums ?? Array(albums.values)
        let songs = selected?.songs ?? tracks.values.filter { $0.bookId == nil }
        var credits: Set<String> = []
        var albumCovers: [String: MusicAlbum] = [:]
        var songCovers: [String: String] = [:]

        func preferCover(from album: MusicAlbum, for artistID: String) {
            guard album.coverId != nil else { return }
            if let current = albumCovers[artistID],
               (current.year ?? 0, current.sortTitle, current.id) >= (album.year ?? 0, album.sortTitle, album.id) {
                return
            }
            albumCovers[artistID] = album
        }

        // Use album and track credits so loose tracks and guest appearances are searchable.
        for album in releases {
            for id in album.artistIds {
                credits.insert(id)
                preferCover(from: album, for: id)
            }
        }
        for song in songs {
            let album = song.albumId.flatMap { albums[$0] }
            for id in song.artistIds {
                credits.insert(id)
                if let album { preferCover(from: album, for: id) }
                if let cover = song.coverId, songCovers[id].map({ cover < $0 }) ?? true {
                    songCovers[id] = cover
                }
            }
        }

        let visible = artists.values.filter { filter == nil || credits.contains($0.id) }
        let entries = Dictionary(grouping: visible, by: MusicArtistDirectory.letter(for:))
        let letters = entries.keys.sorted { left, right in
            if left == "#" { return false }
            if right == "#" { return true }
            let order = left.localizedStandardCompare(right)
            return order == .orderedSame ? left < right : order == .orderedAscending
        }
        return MusicArtistDirectory(sections: letters.map { letter in
            let members = (entries[letter] ?? []).sorted { left, right in
                let order = left.sortName.localizedStandardCompare(right.sortName)
                return order == .orderedSame ? left.id < right.id : order == .orderedAscending
            }
            return MusicArtistDirectory.Section(letter: letter, entries: members.map { artist in
                MusicArtistDirectory.Entry(artist: artist, coverID: albumCovers[artist.id]?.coverId ?? songCovers[artist.id])
            })
        })
    }
}
