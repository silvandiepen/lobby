// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

struct MusicAlbumView: View {
    let albumID: String
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 52
    @State private var viewportWidth: CGFloat = 0
    @State private var heroHeight: CGFloat = 240

    var body: some View {
        if let album = app.music.album(albumID) {
            let tracks = app.music.tracks(ofAlbum: album.id)
            let width = min(viewportWidth, 1280)
            let margin = TileMetrics.margin(sizeClass)
            let room = max(0, width - 2 * margin)
            let wideHeader = room >= 560 && !typeSize.isAccessibilitySize
            let twoColumns = room >= 750 && !typeSize.isAccessibilitySize
            let backdrop = wideHeader && !reduceTransparency && contrast == .standard ? album.coverId : nil
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Space.l) {
                    hero(album: album, tracks: tracks, width: room, isWide: wideHeader)
                        .padding(.horizontal, margin)
                        .padding(.top, AppTheme.Space.l)
                        .padding(.bottom, AppTheme.Space.l)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heroHeight = $0 }
                    let layout = twoColumns
                        ? AnyLayout(HStackLayout(alignment: .top, spacing: AppTheme.Space.l))
                        : AnyLayout(VStackLayout(alignment: .leading, spacing: AppTheme.Space.l))
                    layout {
                        trackList(album: album, tracks: tracks)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        AlbumInformation(album: album, tracks: tracks)
                            .frame(width: twoColumns ? min(290, room * 0.29) : nil)
                    }
                    .padding(.horizontal, margin)
                }
                .padding(.bottom, AppTheme.Space.xl)
                .frame(maxWidth: 1280, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
            .musicDetailSurface(title: album.title, cover: album.coverId, backdrop: backdrop, height: heroHeight)
            .accessibilityIdentifier("music.albumPage")
        } else {
            ContentUnavailableView("No longer in the library", systemImage: AppSymbol.albums,
                description: Text("This album was removed from Lobby Server."))
        }
    }

    private func hero(album: MusicAlbum, tracks: [MusicTrack], width: CGFloat, isWide: Bool) -> some View {
        let layout = isWide
            ? AnyLayout(HStackLayout(alignment: .bottom, spacing: AppTheme.Space.l))
            : AnyLayout(VStackLayout(alignment: .center, spacing: AppTheme.Space.m))
        let coverSize = isWide ? min(235, width * 0.28) : min(210, width * 0.72)
        return layout {
            MusicCover(coverID: album.coverId, size: coverSize, radius: AppTheme.Radius.card, symbol: AppSymbol.albums)
                .shadow(color: .black.opacity(scheme == .dark ? 0.38 : 0.16), radius: 18, y: 8)
            VStack(alignment: isWide ? .leading : .center, spacing: AppTheme.Space.s) {
                Text(album.title)
                    .font(isWide ? .system(size: min(titleSize, 72), weight: .bold) : .largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("music.albumPage.title")
                if !album.artistCredit.isEmpty {
                    artistCredit(album)
                }
                Text(([album.genres.first, album.year.map(String.init)].compactMap { $0 }
                    + [album.trackCount == 1 ? "1 track" : "\(album.trackCount) tracks"]).joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.lobbySecondary)
                albumActions(album, tracks: tracks, isWide: isWide)
                    .padding(.top, AppTheme.Space.s)
            }
            .multilineTextAlignment(isWide ? .leading : .center)
            .frame(maxWidth: .infinity, alignment: isWide ? .leading : .center)
        }
        .frame(maxWidth: .infinity, alignment: isWide ? .leading : .center)
    }

    @ViewBuilder
    private func artistCredit(_ album: MusicAlbum) -> some View {
        if album.artistIds.count == 1, let artist = album.artistIds.first {
            NavigationLink(value: Route.musicArtist(artist)) {
                Text(album.artistCredit)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lobbyAccent(scheme))
            .font(.title3.weight(.semibold))
        } else {
            Text(album.artistCredit)
                .foregroundStyle(Color.lobbyAccent(scheme))
                .font(.title3.weight(.semibold))
        }
    }

    private func albumActions(_ album: MusicAlbum, tracks: [MusicTrack], isWide: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            if isWide {
                HStack(spacing: AppTheme.Space.m) {
                    playButtons(album).frame(minWidth: 225, maxWidth: 360)
                    moreActions(album, tracks: tracks)
                }
            }
            VStack(alignment: isWide ? .leading : .center, spacing: AppTheme.Space.s) {
                playButtons(album).frame(maxWidth: 360)
                moreActions(album, tracks: tracks)
            }
        }
    }

    private func playButtons(_ album: MusicAlbum) -> some View {
        let music = app.music
        let current = music.player.isCurrent(album: album.id)
        let playing = current && music.player.isPlaying
        return PlayButtons(
            playTitle: playing ? "Pause" : (current ? "Resume" : "Play"),
            playSymbol: playing ? "pause.fill" : AppSymbol.play,
            play: { app.togglePlayback(of: album) },
            shuffle: { music.play(album: album, shuffled: true) })
    }

    private func moreActions(_ album: MusicAlbum, tracks: [MusicTrack]) -> some View {
        HStack(spacing: AppTheme.Space.s) {
            MusicFavouriteButton(id: album.id, kind: .album)
            MusicDownloadButton(collectionID: album.id) { app.music.download(album) }
            SpeakerPlayOnButton(audio: .album(album))
            KidsFriendlyMenu(target: .music(.album, album.id), marked: album.kidsFriendly) {
                MusicTrackMenu(tracks: tracks)
                if let artist = album.artistIds.first {
                    NavigationLink(value: Route.musicArtist(artist)) {
                        Label("Go to Artist", systemImage: AppSymbol.artists)
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44)
                    .background(Color.lobbyChip(scheme), in: Circle())
            }
            .menuStyle(.button)
            .buttonStyle(.lobbyIcon)
            .accessibilityLabel("More")
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func trackList(album: MusicAlbum, tracks: [MusicTrack]) -> some View {
        let multipleDiscs = Set(tracks.map { $0.disc ?? 1 }).count > 1
        return LazyVStack(alignment: .leading, spacing: 0) {
            HStack(spacing: AppTheme.Space.m) {
                Text("#").frame(width: MusicTrackRow.numberWidth)
                Text("Title").frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "clock")
                    .frame(width: MusicTrackRow.timeWidth, alignment: .trailing)
                Color.clear.frame(width: MusicTrackRow.menuWidth, height: 1)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.lobbySecondary)
            .padding(.horizontal, AppTheme.Space.s)
            .padding(.bottom, AppTheme.Space.s)
            .accessibilityHidden(true)
            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                let disc = track.disc ?? 1
                if multipleDiscs, index == 0 || (tracks[index - 1].disc ?? 1) != disc {
                    Text("Disc \(disc)")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, AppTheme.Space.m)
                        .padding(.vertical, AppTheme.Space.s)
                        .accessibilityAddTraits(.isHeader)
                }
                MusicTrackRow(
                    track: track, number: track.track ?? index + 1,
                    showsArtist: !track.artistCredit.isEmpty && track.artistCredit.localizedCaseInsensitiveCompare(album.artistCredit) != .orderedSame,
                    inAlbum: true, displayTitle: album.displayTitle(for: track)
                ) {
                    app.music.play(album: album, startAt: index)
                }
                if index < tracks.count - 1 {
                    Divider().opacity(0.45).padding(.horizontal, AppTheme.Space.s)
                }
            }
        }
        .accessibilityIdentifier("music.albumPage.tracks")
    }
}

extension View {
    /// The artwork fills the top inset separately from the scroll view's layout.
    func musicDetailSurface(title: String, cover: String?, backdrop: String?, height: CGFloat) -> some View {
        modifier(MusicDetailSurface(title: title, cover: cover, backdrop: backdrop, height: height))
    }
}

private struct MusicDetailSurface: ViewModifier {
    let title: String
    let cover: String?
    let backdrop: String?
    let height: CGFloat
    @Environment(\.colorScheme) private var scheme
    @State private var scrollPosition = ScrollPosition.top

    private enum ScrollPosition {
        case top
        case hero
        case tracks
    }

    func body(content: Content) -> some View {
        content
            .clipped()
            .mask {
                VStack(spacing: 0) {
                    if scrollPosition != .top {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                            .frame(height: AppTheme.Space.l)
                    }
                    Rectangle()
                }
            }
            .background {
                GeometryReader { proxy in
                    ZStack(alignment: .top) {
                        Color.lobbyBackground(scheme)
                        if let backdrop {
                            MusicHeroArtwork(coverID: backdrop)
                                .frame(height: height + proxy.safeAreaInsets.top)
                        }
                    }
                    .ignoresSafeArea(edges: .top)
                }
            }
            .clearTop(backdrop != nil)
            .onScrollGeometryChange(for: ScrollPosition.self) {
                let distance = $0.contentOffset.y + $0.contentInsets.top
                if distance < 6 { return .top }
                return distance >= max(36, height - 48) ? .tracks : .hero
            } action: { _, position in
                scrollPosition = position
            }
            .modifier(PictureTitleToolbar(title: title, artwork: cover.map(Artwork.musicCover), showsTitle: scrollPosition == .tracks))
            #if os(macOS)
            .toolbarBackgroundVisibility(backdrop == nil ? .automatic : .hidden, for: .windowToolbar)
            #endif
    }
}

struct MusicHeroArtwork: View {
    let coverID: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * 0.74
            ArtworkView(artwork: .musicCover(coverID), width: width) { Color.clear }
                .frame(width: width, height: proxy.size.height)
                .clipped()
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.75)],
                        startPoint: .leading, endPoint: .trailing)
                }
                .mask {
                    LinearGradient(stops: [.init(color: .white, location: 0.24), .init(color: .clear, location: 1)],
                        startPoint: .top, endPoint: .bottom)
                }
                .saturation(0.65)
                .opacity(scheme == .dark ? 0.42 : 0.22)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct AlbumInformation: View {
    let album: MusicAlbum
    let tracks: [MusicTrack]
    @Environment(\.artworkColors) private var colors
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let formats = Set(tracks.map { $0.file.container.uppercased() }).subtracting(["UNKNOWN", ""]).sorted()
        VStack(alignment: .leading, spacing: AppTheme.Space.m) {
            Text("About this album")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if album.durationMs > 0 {
                info("Duration", systemImage: "clock", value: MusicTime.long(album.durationMs))
            }
            if album.discCount > 1 {
                info("Discs", systemImage: "opticaldisc", value: String(album.discCount))
            }
            if !formats.isEmpty {
                info("Audio formats", systemImage: "waveform", value: formats.joined(separator: ", "))
            }
            if !album.genres.isEmpty {
                Divider().opacity(0.6)
                Text("Genres")
                    .font(.subheadline.weight(.semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), alignment: .leading)], alignment: .leading) {
                    ForEach(album.genres, id: \.self) { genre in
                        Text(genre)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, AppTheme.Space.s)
                            .padding(.vertical, AppTheme.Space.xs)
                            .background(Color.lobbyChip(scheme), in: Capsule())
                    }
                }
            }
        }
        .padding(AppTheme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.map { Color($0.panel) } ?? .lobbySurface(scheme), in: RoundedRectangle(cornerRadius: AppTheme.Radius.card))
        .accessibilityIdentifier("music.albumPage.information")
    }

    private func info(_ label: String, systemImage: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.Space.s) {
            Label(label, systemImage: systemImage)
                .foregroundStyle(.lobbySecondary)
            Spacer(minLength: AppTheme.Space.xs)
            Text(value)
                .multilineTextAlignment(.trailing)
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }
}
