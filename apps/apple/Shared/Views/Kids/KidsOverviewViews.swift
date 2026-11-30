// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

// The kids overview: rows of big tiles, in the kids look, with a "See all" to a plain grid of
// the same tiles. Only what the child may see is in them (docs/kids.md).

/// One tile: a film or series opens its page, a story opens its page, an album plays where the
/// child is (and shows a pause sign while it does).
struct KidsEntryTile: View {
    let entry: KidsEntry
    let width: CGFloat
    @Environment(AppModel.self) private var app

    var body: some View {
        switch entry.kind {
        case .title(let item):
            KidsPosterLink(item: item, width: width)
        case .story(let book):
            let route = KidsRoute(storyID: book.id)
            NavigationLink(value: route) {
                KidsCoverTile(
                    title: book.title, coverID: book.coverId, width: width,
                    fraction: app.storyPlace(book).fraction, symbol: AppSymbol.audiobooks)
            }
            .buttonStyle(.kidsTile(opens: route))
            .accessibilityIdentifier("kids.story.\(book.title)")
        case .album(let album):
            let player = app.music.player
            Button {
                app.togglePlayback(of: album)
            } label: {
                KidsCoverTile(
                    title: album.title, coverID: album.coverId, width: width, fraction: nil, symbol: AppSymbol.albums,
                    playsAtOnce: true, isPlaying: player.isPlaying && player.isCurrent(album: album.id))
            }
            .buttonStyle(.kidsPlayer)
            .accessibilityAddTraits(.startsMediaSession)
            .accessibilityIdentifier("kids.album.\(album.title)")
        }
    }
}

/// A titled row of tiles that scrolls sideways, with "See all" at its end of the title.
struct KidsTileRow: View {
    let listing: KidsListing
    let entries: [KidsEntry]
    let width: CGFloat
    var showsSeeAll = true

    var body: some View {
        let title = listing.title
        VStack(alignment: .leading, spacing: AppTheme.Space.m) {
            HStack {
                KidsRowTitle(title: title, symbol: listing.symbol, tint: listing.tint)
                Spacer(minLength: AppTheme.Space.m)
                if showsSeeAll {
                    NavigationLink(value: KidsRoute(listing: listing)) {
                        HStack(spacing: AppTheme.Space.xs) {
                            Text("See all")
                            Image(systemName: "chevron.right")
                                .font(.subheadline.weight(.bold))
                        }
                        .font(.title3.weight(.bold))
                        .kidsWords()
                        .padding(.horizontal, AppTheme.Space.m)
                        .frame(minHeight: 44)
                        .background(.ultraThinMaterial, in: Capsule())
                        .background(Color.black.opacity(0.25), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.lobbyPill)
                    .accessibilityLabel("See all \(title)")
                    .accessibilityIdentifier("kids.seeAll.\(title)")
                }
            }
            .padding(.horizontal, KidsTheme.margin)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: KidsTheme.gap) {
                    ForEach(entries) { entry in
                        KidsEntryTile(entry: entry, width: width)
                            .edgeEase(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .modifier(ShelfScrolling(margin: KidsTheme.margin))
        }
        .arrives(2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("kids.row.\(title)")
    }
}

/// The tiles in rows, two across on a phone and as many as fit in a wide window.
struct KidsTileGrid: View {
    let entries: [KidsEntry]
    let room: CGFloat
    let isWide: Bool

    var body: some View {
        let columns = isWide ? max(3, Int(room / 230)) : 2
        let width = ((room - CGFloat(columns - 1) * KidsTheme.gap) / CGFloat(columns)).rounded(.down)
        LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(width), spacing: KidsTheme.gap, alignment: .top), count: columns),
            spacing: KidsTheme.gap + 6
        ) {
            ForEach(entries) { KidsEntryTile(entry: $0, width: width) }
        }
        .padding(.horizontal, KidsTheme.margin)
    }
}

/// "See all": every story, album or new thing, as big tiles.
struct KidsListingView: View {
    let listing: KidsListing
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isWide: Bool { sizeClass == .regular }

    var body: some View {
        let entries = app.kidsEntries(of: listing)
        GeometryReader { proxy in
            let room = max(200, proxy.size.width - 2 * KidsTheme.margin)
            ScrollView {
                VStack(alignment: .leading, spacing: KidsTheme.gap + 10) {
                    Text(listing.title)
                        .kidsHeading(42)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .kidsWords()
                        .padding(.horizontal, KidsTheme.margin)
                        .padding(.top, 88)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("kids.heading")
                    KidsTileGrid(entries: entries, room: room, isWide: isWide)
                }
                .padding(.bottom, KidsTheme.gap)
            }
            .scrollIndicators(.hidden)
        }
        .artworkBackground(
            entries.prefix(3).compactMap { entry -> String? in
                switch entry.kind {
                case .story(let book): book.coverId
                case .album(let album): album.coverId
                case .title: nil
                }
            }.map(Artwork.musicCover), kids: true)
        .accessibilityIdentifier("kids.listing.\(listing.rawValue)")
    }
}

extension AppModel {
    /// What the kids overview lists for one kind, from what this child may see: the films from
    /// the child's library, the music from the catalogue the server filtered for them.
    func kidsEntries(of listing: KidsListing) -> [KidsEntry] {
        switch listing {
        case .newVideos:
            return kidsControl.screen.showsFilms ? KidsOverview.newVideos(in: kidsLibrary) : []
        case .newAudio:
            guard music.isAvailable else { return [] }
            let catalogue = kidsMusic
            return KidsOverview.newAudio(
                books: Array(catalogue.books.values), albums: Array(catalogue.albums.values), now: environment.now(), limit: nil)
        case .stories:
            return music.isAvailable ? KidsOverview.stories(kidsMusic.sortedBooks, limit: nil) : []
        case .albums:
            return music.isAvailable ? KidsOverview.albums(kidsMusic.sortedAlbums, limit: nil) : []
        case .christmas:
            return seasonalKidsFilms(.christmas).map { KidsEntry(kind: .title($0), addedAt: $0.addedAt) }
        }
    }
}
