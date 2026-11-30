// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit

extension MusicAlbum {
    /// Some files repeat the album's metadata before the song name in their title tag.
    func displayTitle(for track: MusicTrack) -> String {
        guard !title.isEmpty else { return track.title }
        let album = NSRegularExpression.escapedPattern(for: title)
        let number = track.track.map { "(?:0*\($0)(?:\\s*[.)-]\\s*|\\s+))?" } ?? ""
        let releaseYear = year.map { "(?:\\s*\\(\($0)\\))?" } ?? ""
        let separator = "\\s+[-–—]\\s+"
        let credits = artistCredit == track.artistCredit ? [artistCredit] : [artistCredit, track.artistCredit]
        for credit in credits where !credit.isEmpty {
            let artist = NSRegularExpression.escapedPattern(for: credit)
            let prefix = "^\\s*\(number)\(artist)\(releaseYear)\(separator)\(album)\(separator)(?=\\S)"
            if let match = track.title.range(of: prefix, options: [.regularExpression, .caseInsensitive]) {
                return String(track.title[match.upperBound...])
            }
        }
        return track.title
    }
}
