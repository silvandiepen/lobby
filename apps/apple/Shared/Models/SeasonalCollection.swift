// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit

/// A calendar window and a set of films from an already-filtered library.
enum SeasonalCollection: String, Hashable, Sendable {
    case christmas

    var title: String {
        switch self {
        case .christmas: "Christmas Movies"
        }
    }

    static func active(on date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> Self? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let isChristmas = month == 12 || (month == 11 && day >= 25) || (month == 1 && day <= 6)
        return isChristmas ? .christmas : nil
    }

    func films(in items: [Item]) -> [Item] {
        switch self {
        case .christmas:
            items.filter { item in
                guard item.kind == .movie else { return false }
                let title = Self.normalized(item.title)
                let words = title.split(separator: " ")
                if words.contains(where: Self.christmasWords.contains) { return true }
                if item.categories.contains(where: { Self.christmasCategories.contains(Self.normalized($0)) }) {
                    return true
                }
                guard let years = Self.christmasClassics[title] else { return false }
                return item.year.map(years.contains) ?? true
            }
        }
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static let christmasWords: Set<Substring> = ["christmas", "kerstmis", "kerst"]
    private static let christmasCategories: Set<String> = ["christmas", "christmas movies", "christmas films", "kerst", "kerstfilms"]

    /// Film titles without a holiday word. A year disambiguates reused titles like Elf.
    private static let christmasClassics: [String: Set<Int>] = [
        "carol": [2015],
        "die hard": [1988],
        "dr seuss the grinch": [2018],
        "elf": [2003],
        "gremlins": [1984],
        "home alone": [1990],
        "home alone 2 lost in new york": [1992],
        "it s a wonderful life": [1946],
        "jingle all the way": [1996],
        "kiss kiss bang bang": [2005],
        "klaus": [2019],
        "love actually": [2003],
        "miracle on 34th street": [1947, 1994],
        "noelle": [2019],
        "olaf s frozen adventure": [2017],
        "prancer": [1989],
        "robin robin": [2021],
        "scrooge": [1935, 1951, 1970],
        "scrooged": [1988],
        "spirited": [2022],
        "the apartment": [1960],
        "the bishop s wife": [1947],
        "the family man": [2000],
        "the family stone": [2005],
        "the grinch": [2018],
        "the holdovers": [2023],
        "the holiday": [2006],
        "the polar express": [2004],
        "the preacher s wife": [1996],
        "the ref": [1994],
        "the santa clause": [1994],
        "the santa clause 2": [2002],
        "the santa clause 3 the escape clause": [2006],
        "the shop around the corner": [1940],
        "the snowman": [1982],
        "the snowman and the snowdog": [2012],
        "the star": [2017],
        "tokyo godfathers": [2003],
    ]
}
