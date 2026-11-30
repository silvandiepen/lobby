// SPDX-License-Identifier: MPL-2.0
/// What a tap on the kids screens leads to: a film, a series, one of the categories, or a story.
struct KidsRoute: Hashable, Sendable {
    var itemID = ""
    /// `CategoryShelf.id`. Then there is no film or series.
    var categoryID: String? = nil
    /// Opened from On here: a series shows only the episodes on this device.
    var onlyOnDevice = false
    /// A story (an audiobook), by its id. Then there is no film or series.
    var storyID: String? = nil
    /// A page of all of one kind, as big tiles ("See all"). Then there is no film, series or story.
    var listing: KidsListing? = nil
}

/// What a "See all" shows.
enum KidsListing: String, Hashable, Sendable {
    case newVideos, newAudio, stories, albums, christmas

    var title: String {
        switch self {
        case .newVideos: "New to Watch"
        case .newAudio: "New to Listen"
        case .stories: "Stories"
        case .albums: "Music Albums"
        case .christmas: SeasonalCollection.christmas.title
        }
    }

    var symbol: String {
        switch self {
        case .newVideos: "play.rectangle.fill"
        case .newAudio: "sparkles"
        case .stories: AppSymbol.audiobooks
        case .albums: "music.note"
        case .christmas: "gift.fill"
        }
    }

    var tint: KidsTheme.Section {
        switch self {
        case .newVideos: .movies
        case .christmas: .onHere
        case .newAudio, .stories, .albums: .stories
        }
    }
}

/// The places of the kids screens.
enum KidsSection: String, CaseIterable, Hashable, Sendable {
    case home, stories, movies, series, onHere

    var theme: KidsTheme.Section {
        switch self {
        case .home: .home
        case .stories: .stories
        case .movies: .movies
        case .series: .series
        case .onHere: .onHere
        }
    }

    /// On the tab.
    var name: String {
        switch self {
        case .home: "Home"
        case .stories: "Stories"
        case .movies: "Movies"
        case .series: "Series"
        case .onHere: "On here"
        }
    }

    var symbol: String {
        switch self {
        case .home: AppSymbol.library
        case .stories: AppSymbol.stories
        case .movies: AppSymbol.movies
        case .series: AppSymbol.series
        case .onHere: AppSymbol.downloads
        }
    }
}
