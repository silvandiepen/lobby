// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

struct MusicArtistView: View {
    let artistID: String
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isNearTop = true
    @State private var heroHeight: CGFloat = 190

    var body: some View {
        let catalogue = app.music.catalogue
        if let artist = app.music.artist(artistID) {
            let albums = catalogue.albums(ofArtist: artist.id)
            let releases = albums.filter { $0.artistIds.contains(artist.id) }
            let appearances = albums.filter { !$0.artistIds.contains(artist.id) }
            let songs = catalogue.sortedSongs.filter { $0.artistIds.contains(artist.id) }
            let cover = (releases + appearances).compactMap(\.coverId).first
                ?? songs.lazy.compactMap { catalogue.coverID(of: $0) }.first
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topLeading) {
                    GeometryReader { proxy in
                        let width = min(proxy.size.width, 1280)
                        let margin = TileMetrics.margin(sizeClass)
                        let wide = width >= 610 && !typeSize.isAccessibilitySize
                        let backdrop = wide && !reduceTransparency && contrast == .standard ? cover : nil
                        ScrollView {
                            VStack(alignment: .leading, spacing: AppTheme.Space.l) {
                                header(artist, cover: cover, albumCount: releases.count, songs: songs, wide: wide)
                                    .padding(.horizontal, margin)
                                    .padding(.top, AppTheme.Space.s)
                                    .padding(.bottom, AppTheme.Space.m)
                                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heroHeight = $0 }
                                if !releases.isEmpty { shelf("Albums", albums: releases, width: width) }
                                if !appearances.isEmpty { shelf("Appears On", albums: appearances, width: width) }
                                if !songs.isEmpty {
                                    LazyVStack(alignment: .leading, spacing: 0) {
                                        Text("Songs")
                                            .font(.title3.weight(.semibold))
                                            .accessibilityAddTraits(.isHeader)
                                            .padding(.bottom, AppTheme.Space.s)
                                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, track in
                                            MusicTrackRow(
                                                track: track,
                                                showsArtist: track.artistCredit.localizedCaseInsensitiveCompare(artist.name) != .orderedSame,
                                                displayTitle: track.albumId.flatMap { catalogue.albums[$0]?.displayTitle(for: track) }
                                            ) { app.music.play(songs, startAt: index) }
                                            if index < songs.count - 1 { Divider().opacity(0.45) }
                                        }
                                    }
                                    .padding(.horizontal, margin)
                                    .frame(maxWidth: AppTheme.listWidth, alignment: .leading)
                                }
                            }
                            .padding(.bottom, AppTheme.Space.xl)
                            .frame(width: width, alignment: .leading)
                        }
                        .defaultScrollAnchor(.topLeading, for: .alignment)
                        .contentMargins(.horizontal, 0, for: .scrollContent)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                        .clipped()
                        .musicArtworkUnderToolbar(backdrop, width: width, height: heroHeight + proxy.safeAreaInsets.top,
                                                  isNearTop: $isNearTop)
                    }
                }
            .artworkBackground(cover.map(Artwork.musicCover), muted: true)
            .navigationTitle(sizeClass == .compact ? "" : artist.name)
            .accessibilityIdentifier("music.artistPage")
        } else {
            ContentUnavailableView("No longer in the library", systemImage: AppSymbol.artists,
                description: Text("This artist was removed from Lobby Server."))
        }
    }

    private func header(_ artist: MusicArtist, cover: String?, albumCount: Int, songs: [MusicTrack], wide: Bool) -> some View {
        let layout = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: AppTheme.Space.l))
            : AnyLayout(VStackLayout(alignment: .center, spacing: AppTheme.Space.m))
        return layout {
            MusicCover(coverID: cover, size: wide ? 168 : 128, radius: AppTheme.Radius.card, symbol: AppSymbol.artists)
            VStack(alignment: wide ? .leading : .center, spacing: AppTheme.Space.s) {
                Text(artist.name)
                    .font(wide ? .system(size: 48, weight: .bold) : .largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("music.artistPage.title")
                Text("\(albumCount) \(albumCount == 1 ? "album" : "albums") · \(songs.count) \(songs.count == 1 ? "song" : "songs")")
                    .font(.subheadline)
                    .foregroundStyle(.lobbySecondary)
                HStack(spacing: AppTheme.Space.s) {
                    if !songs.isEmpty {
                        PlayButtons(play: { app.music.play(songs) }, shuffle: { app.music.play(songs, shuffled: true) })
                            .frame(maxWidth: 360)
                    }
                    MusicFavouriteButton(id: artist.id, kind: .artist)
                }
            }
            .multilineTextAlignment(wide ? .leading : .center)
            .frame(maxWidth: .infinity, alignment: wide ? .leading : .center)
        }
        .frame(maxWidth: .infinity, alignment: wide ? .leading : .center)
    }

    private func shelf(_ title: String, albums: [MusicAlbum], width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, TileMetrics.margin(sizeClass))
            CoverGrid { size in
                ForEach(albums) { album in
                    NavigationLink(value: Route.musicAlbum(album.id)) {
                        MusicTile(album: album, width: size, music: app.music)
                    }
                    .buttonStyle(.lobbyTile(opens: Route.musicAlbum(album.id)))
                    .accessibilityIdentifier("music.artistPage.album.\(album.title)")
                }
            }
            .frame(width: width)
        }
    }
}
