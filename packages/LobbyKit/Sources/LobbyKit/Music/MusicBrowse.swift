// SPDX-License-Identifier: MPL-2.0
import Foundation

/// A view of the music already visible to this listener.
public enum MusicBrowseFilter: Hashable, Sendable {
    case genre(String)
    case decade(Int)
    case preset(MusicBrowsePreset)

    public var title: String {
        switch self {
        case .genre(let genre): genre
        case .decade(let start): "\(start)s"
        case .preset(let preset): preset.title
        }
    }

    fileprivate func matcher() -> (Set<String>, Int?) -> Bool {
        switch self {
        case .genre(let genre):
            let key = MusicGenreTag(genre).key
            return { genres, _ in genres.contains(key) }
        case .decade(let start):
            return { _, year in year.map { $0 - $0 % 10 == start } ?? false }
        case .preset(let preset):
            let wanted = preset.genreKeys
            let years = preset.years
            return { genres, year in year.map(years.contains) == true && !genres.isDisjoint(with: wanted) }
        }
    }
}

/// Combinations whose label is more familiar than the underlying tags.
public enum MusicBrowsePreset: String, CaseIterable, Hashable, Sendable {
    case hipHop90s, rock80s, pop2000s, indie2010s, classicSoul, jazz50s60s, techno90s

    public var title: String {
        switch self {
        case .hipHop90s: "90s Hip-Hop"
        case .rock80s: "80s Rock"
        case .pop2000s: "2000s Pop"
        case .indie2010s: "2010s Indie"
        case .classicSoul: "Classic Soul"
        case .jazz50s60s: "50s & 60s Jazz"
        case .techno90s: "90s Techno"
        }
    }

    fileprivate var years: ClosedRange<Int> {
        switch self {
        case .hipHop90s, .techno90s: 1990...1999
        case .rock80s: 1980...1989
        case .pop2000s: 2000...2009
        case .indie2010s: 2010...2019
        case .classicSoul: 1955...1979
        case .jazz50s60s: 1950...1969
        }
    }

    fileprivate var genreKeys: Set<String> {
        switch self {
        case .hipHop90s: ["hip hop", "east coast hip hop", "west coast hip hop", "gangsta rap", "boom bap", "conscious hip hop"]
        case .rock80s: ["rock", "hard rock", "classic rock", "alternative rock", "glam rock", "arena rock"]
        case .pop2000s: ["pop", "dance pop", "teen pop", "electropop", "pop rock"]
        case .indie2010s: ["indie", "indie rock", "indie pop", "indie folk", "indietronica"]
        case .classicSoul: ["soul", "southern soul", "deep soul", "northern soul", "motown", "philly soul", "soul funk"]
        case .jazz50s60s: ["jazz", "bebop", "hard bop", "post bop", "cool jazz", "modal jazz", "free jazz", "vocal jazz"]
        case .techno90s: ["techno", "detroit techno", "minimal techno", "acid techno", "dub techno", "hard techno"]
        }
    }
}

public struct MusicBrowseOptions: Sendable {
    public var genres: [String] = []
    public var decades: [Int] = []
}

public struct MusicBrowseResults: Sendable {
    public var albums: [MusicAlbum]
    public var songs: [MusicTrack]
}

extension MusicCatalogue {
    public var browseOptions: MusicBrowseOptions {
        var labels: [String: String] = [:]
        var decades: Set<Int> = []
        func collect(_ genres: [String], _ year: Int?) {
            for raw in genres {
                let tag = MusicGenreTag(raw)
                guard !tag.key.isEmpty else { continue }
                if let existing = labels[tag.key] {
                    labels[tag.key] = min(existing, tag.label)
                } else {
                    labels[tag.key] = tag.label
                }
            }
            if let year = validMusicYear(year) { decades.insert(year - year % 10) }
        }
        for album in albums.values { collect(album.genres, album.year) }
        for track in tracks.values where track.bookId == nil && track.available {
            collect(track.genres, track.year)
        }
        return MusicBrowseOptions(
            genres: labels.values.sorted { $0.localizedStandardCompare($1) == .orderedAscending },
            decades: decades.sorted(by: >))
    }

    public func browse(_ filter: MusicBrowseFilter) -> MusicBrowseResults {
        let matches = filter.matcher()
        let songs = sortedSongs.filter { track in
            guard track.available else { return false }
            let album = track.albumId.flatMap { albums[$0] }
            let trackGenres = genreKeys(track.genres)
            let genres = trackGenres.isEmpty ? genreKeys(album?.genres ?? []) : trackGenres
            return matches(genres, validMusicYear(track.year) ?? validMusicYear(album?.year))
        }
        let matchingAlbumIDs = Set(songs.compactMap(\.albumId))
        let matchingAlbums = sortedAlbums.filter { album in
            matchingAlbumIDs.contains(album.id) ||
                matches(genreKeys(album.genres), validMusicYear(album.year))
        }
        return MusicBrowseResults(albums: matchingAlbums, songs: songs)
    }
}

private func validMusicYear(_ year: Int?) -> Int? {
    guard let year, (1000...2999).contains(year) else { return nil }
    return year
}

private func genreKeys(_ values: [String]) -> Set<String> {
    Set(values.map { MusicGenreTag($0).key }.filter { !$0.isEmpty })
}

private struct MusicGenreTag {
    let key: String
    let label: String

    init(_ raw: String) {
        let text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let words = folded.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        switch words {
        case "hiphop", "hip hop", "hiphop rap", "hip hop rap", "rap hip hop", "rap":
            key = "hip hop"
            label = "Hip-Hop"
        case "r b", "rb", "rnb", "rhythm and blues":
            key = "r b"
            label = "R&B"
        default:
            key = words
            label = text
        }
    }
}
