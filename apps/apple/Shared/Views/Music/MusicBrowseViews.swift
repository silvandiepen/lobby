// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

struct MusicBrowseView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let options = app.music.catalogue.browseOptions
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppTheme.Space.l) {
                section("Presets", filters: MusicBrowsePreset.allCases.map(MusicBrowseFilter.preset), symbol: "sparkles")
                section("Genres", filters: options.genres.map(MusicBrowseFilter.genre), symbol: "tag")
                if !options.decades.isEmpty {
                    section("Decades", filters: options.decades.map(MusicBrowseFilter.decade), symbol: "calendar")
                }
            }
            .frame(maxWidth: AppTheme.listWidth)
            .padding(.horizontal, TileMetrics.margin(sizeClass))
            .padding(.vertical, AppTheme.Space.m)
            .frame(maxWidth: .infinity)
        }
        .lobbyPage()
        .navigationTitle("Genres")
        .accessibilityIdentifier("music.genres")
    }

    private func section(_ title: String, filters: [MusicBrowseFilter], symbol: String) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.Space.s) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.lobbySecondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, AppTheme.Space.m)
            LazyVStack(spacing: 0) {
                if filters.isEmpty {
                    Text("No genre tags in this library yet.")
                        .foregroundStyle(.lobbySecondary)
                        .padding(.horizontal, AppTheme.Space.l)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                ForEach(filters, id: \.self) { filter in
                    NavigationLink(value: Route.musicBrowse(filter)) {
                        HStack(spacing: AppTheme.Space.m) {
                            Label(filter.title, systemImage: symbol)
                                .labelStyle(.titleAndIcon)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.lobbySecondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(MusicBrowseRowStyle())
                    if filter != filters.last {
                        Divider()
                            .padding(.leading, AppTheme.Space.l)
                    }
                }
            }
            .background(Color.lobbySurface(scheme))
            .clipShape(.rect(cornerRadius: AppTheme.Radius.card))
        }
    }
}

private struct MusicBrowseRowStyle: ButtonStyle {
    @Environment(\.motion) private var motion
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, AppTheme.Space.l)
            .padding(.vertical, AppTheme.Space.s)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Color.primary.opacity(configuration.isPressed ? 0.15 : isHovered ? 0.08 : 0))
            .foregroundStyle(.primary)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .animation(motion.animation(.hover), value: isHovered)
            .animation(motion.animation(.press), value: configuration.isPressed)
    }
}

struct MusicBrowseResultsView: View {
    let filter: MusicBrowseFilter
    @Environment(AppModel.self) private var app

    var body: some View {
        let music = app.music
        let results = music.catalogue.browse(filter)
        Group {
            if results.albums.isEmpty && results.songs.isEmpty {
                ContentUnavailableView(
                    "No matches", systemImage: "tag",
                    description: Text("This filter uses the genre and year tags in your library."))
            } else {
                List {
                    if !results.songs.isEmpty {
                        PlayButtons(play: { music.play(results.songs) }, shuffle: { music.play(results.songs, shuffled: true) })
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                    if !results.albums.isEmpty {
                        Section("Albums") {
                            ForEach(results.albums) { album in
                                NavigationLink(value: Route.musicAlbum(album.id)) {
                                    HStack(spacing: AppTheme.Space.m) {
                                        MusicCover(coverID: album.coverId, size: 44, radius: 8)
                                        VStack(alignment: .leading) {
                                            Text(album.title)
                                            Text(album.artistCredit)
                                                .font(.subheadline)
                                                .foregroundStyle(.lobbySecondary)
                                        }
                                    }
                                }
                                .lobbyPanelRow(isFirst: album.id == results.albums.first?.id, isLast: album.id == results.albums.last?.id)
                            }
                        }
                    }
                    if !results.songs.isEmpty {
                        Section("Songs") {
                            ForEach(Array(results.songs.enumerated()), id: \.element.id) { index, track in
                                MusicTrackRow(track: track) { music.play(results.songs, startAt: index) }
                                    .lobbyPanelRow(isFirst: index == 0, isLast: index == results.songs.count - 1)
                            }
                        }
                    }
                }
                .lobbyReadableList()
            }
        }
        .lobbyPage()
        .navigationTitle(filter.title)
        .accessibilityIdentifier("music.browseResults")
    }
}
