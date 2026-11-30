// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit

// Stories: the household's audiobooks, for a child who listens and beside the films they were
// made from (docs/decisions.md, "Stories").
extension AppModel {
    /// The places on the kids bar: Stories while the child may listen now.
    var kidsSections: [KidsSection] {
        KidsSection.places(listens: music.isAvailable)
    }

    /// Stories and the films of the same name that this viewer has. A child's are only what
    /// it may see.
    var storyFilms: StoryFilms {
        let books = (showsKidsScreens ? kidsMusic : music.catalogue).books
        guard music.isAvailable, !books.isEmpty else { return StoryFilms(books: [], films: []) }
        let films = (showsKidsScreens ? kidsLibrary.catalogue : catalogue).items(ofKind: .movie)
        return StoryFilms(books: books.values, films: films)
    }

    /// The film of a story, where it may be opened: for a child only while it may look at
    /// films at all.
    func film(ofStory book: MusicBook) -> Item? {
        if showsKidsScreens, !kidsControl.screen.showsFilms { return nil }
        return storyFilms.film(ofBook: book.id)
    }

    /// The story of a film, while the viewer may listen.
    func story(ofFilm item: Item) -> MusicBook? {
        guard item.kind == .movie else { return nil }
        return storyFilms.story(ofFilm: item.id)
    }

    /// Where this viewer is in a story, with the player's own place while it plays.
    func storyPlace(_ book: MusicBook) -> StoryPlace {
        let player = music.player
        let playing = player.book?.id == book.id ? player.bookPositionMs : nil
        return StoryPlace(book: book, progress: music.bookProgress[book.id], playingMs: playing)
    }

    /// Plays a story in place, using the saved position by default.
    /// - Parameter opensPlayer: Open the full player at once, as a television does.
    func listen(to book: MusicBook, fromBeginning: Bool = false, opensPlayer: Bool = false) {
        guard !isKidsMode || kidsMusic.books[book.id] != nil else { return }
        let player = music.player
        if !fromBeginning, player.book?.id == book.id {
            if !player.isPlaying { player.resume() }
        } else {
            player.play(book: book, fromBeginning: fromBeginning)
        }
        if opensPlayer { openPlayer() }
    }

    /// Plays an album from its start, in place (see `listen(to:opensPlayer:)`).
    func listen(to album: MusicAlbum, opensPlayer: Bool = false) {
        if isKidsMode {
            music.play(kidsMusic.tracks(ofAlbum: album.id))
        } else {
            music.play(album: album)
        }
        if opensPlayer { openPlayer() }
    }

    /// The button of a story's page: starts it, or pauses and resumes it while it is the one playing.
    func togglePlayback(of book: MusicBook) {
        guard !isKidsMode || kidsMusic.books[book.id] != nil else { return }
        let player = music.player
        if player.isCurrent(book: book) {
            player.togglePlay()
        } else {
            player.play(book: book)
        }
    }

    /// The button of an album's page: starts it, or pauses and resumes it while it is the one playing.
    func togglePlayback(of album: MusicAlbum) {
        let player = music.player
        if player.isCurrent(album: album.id) {
            player.togglePlay()
        } else {
            listen(to: album)
        }
    }

    /// Opens the dedicated playback controls.
    func openPlayer(showingQueue: Bool = false) {
        guard music.player.isActive else { return }
        music.player.showsNowPlayingQueue = showingQueue
        music.player.showsNowPlaying = true
    }

    /// The stories this viewer began, the latest first.
    var continueListening: [MusicBook] {
        music.isAvailable ? music.catalogue.continueListening(music.bookProgress) : []
    }

    /// A bound device already gets its allowed folders from the server. Shared devices apply the child's own plan.
    var kidsMusic: MusicCatalogue {
        let catalogue = music.catalogue
        if isBoundToKids {
            return kidsControl.hearsOnlyKidsMusic ? catalogue.forKids : catalogue
        }
        guard let profileID = activeProfile?.id, let scope = kidsControl.musicScope(for: profileID) else {
            return MusicCatalogue()
        }
        if let chosen = scope.chosen { return catalogue.limited(toMusicSources: Set(chosen)) }
        return scope.markedOnly ? catalogue.forKids : catalogue
    }

    /// The stories a child began, within what they may hear.
    var kidsContinueListening: [MusicBook] {
        music.isAvailable ? kidsMusic.continueListening(music.bookProgress) : []
    }
}
