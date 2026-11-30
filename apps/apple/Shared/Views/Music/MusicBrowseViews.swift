// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

struct MusicBrowseView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let options = app.music.catalogue.browseOptions
        List {
            Section("Presets") {
                links(MusicBrowsePreset.allCases.map(MusicBrowseFilter.preset), symbol: "sparkles")
            }
            Section("Genres") {
                if options.genres.isEmpty {
                    Text("No genre tags in this library yet.")
                        .foregroundStyle(.lobbySecondary)
                } else {
                    links(options.genres.map(MusicBrowseFilter.genre), symbol: "tag")
                }
            }
            if !options.decades.isEmpty {
                Section("Decades") {
                    links(options.decades.map(MusicBrowseFilter.decade), symbol: "calendar")
                }
            }
        }
        .lobbyReadableList()
        .lobbyPage()
        .navigationTitle("Genres")
        .accessibilityIdentifier("music.genres")
    }

    private func links(_ filters: [MusicBrowseFilter], symbol: String) -> some View {
        ForEach(filters, id: \.self) { filter in
            NavigationLink(value: Route.musicBrowse(filter)) {
                Label(filter.title, systemImage: symbol)
            }
            .lobbyPanelRow(isFirst: filter == filters.first, isLast: filter == filters.last)
        }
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
