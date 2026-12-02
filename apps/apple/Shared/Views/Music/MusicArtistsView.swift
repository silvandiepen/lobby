// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

struct MusicArtistsView: View {
    @Environment(AppModel.self) private var app
    @State private var filter: MusicBrowseFilter?

    var body: some View {
        let catalogue = app.music.catalogue
        Group {
            if catalogue.artists.isEmpty {
                MusicEmpty()
            } else {
                ArtistResults(
                    directory: catalogue.artistDirectory(filter: filter),
                    options: catalogue.browseOptions,
                    filter: $filter)
            }
        }
        .lobbyPage()
        .navigationTitle("Artists")
    }
}

private struct ArtistResults: View {
    let directory: MusicArtistDirectory
    let options: MusicBrowseOptions
    @Binding var filter: MusicBrowseFilter?
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var letter: String?

    var body: some View {
        let sections = directory.sections(matching: query, startingWith: letter)
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AppTheme.Space.s) {
                    search.frame(minWidth: 180)
                    filters
                }
                VStack(alignment: .leading, spacing: AppTheme.Space.s) {
                    search
                    filters
                }
            }
            .padding(.horizontal, AppTheme.Space.page)
            .padding(.vertical, AppTheme.Space.s)
            .frame(maxWidth: AppTheme.listWidth)

            if sections.isEmpty {
                ContentUnavailableView {
                    Label("No artists found", systemImage: "magnifyingglass")
                } description: {
                    Text("Try another name or clear the filters.")
                } actions: {
                    Button("Clear Search and Filters") {
                        query = ""
                        letter = nil
                        filter = nil
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                artistList(sections)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var search: some View {
        HStack(spacing: AppTheme.Space.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.lobbySecondary)
                .accessibilityHidden(true)
            TextField("Search artists", text: $query)
                .textFieldStyle(.plain)
                .accessibilityIdentifier("music.artists.search")
            if !query.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.lobbySecondary)
            }
        }
        .padding(.horizontal, AppTheme.Space.m)
        .frame(minHeight: 44)
        .background(Color.lobbySurface(scheme), in: RoundedRectangle(cornerRadius: AppTheme.Radius.control))
    }

    private var filters: some View {
        HStack(spacing: AppTheme.Space.s) {
            Menu {
                letterOption(nil, title: "All letters")
                ForEach(directory.sections) { section in
                    letterOption(section.letter, title: section.letter == "#" ? "Numbers and symbols" : section.letter)
                }
            } label: {
                Label(letter ?? "A–Z", systemImage: "textformat")
                    .lineLimit(1)
            }
            .accessibilityLabel("Starting letter")
            .accessibilityValue(letter ?? "All letters")
            .accessibilityIdentifier("music.artists.letter")

            Menu {
                filterOption(nil, title: "All music")
                if !options.genres.isEmpty {
                    Menu("Genres", systemImage: "tag") {
                        ForEach(options.genres, id: \.self) { genre in
                            filterOption(.genre(genre), title: genre)
                        }
                    }
                }
                if !options.decades.isEmpty {
                    Menu("Decades", systemImage: "calendar") {
                        ForEach(options.decades, id: \.self) { decade in
                            filterOption(.decade(decade), title: "\(decade)s")
                        }
                    }
                }
                Menu("Presets", systemImage: "sparkles") {
                    ForEach(MusicBrowsePreset.allCases, id: \.self) { preset in
                        filterOption(.preset(preset), title: preset.title)
                    }
                }
            } label: {
                Label(filter?.title ?? "Filter", systemImage: "line.3.horizontal.decrease")
                    .lineLimit(1)
                    .frame(maxWidth: 165)
            }
            .accessibilityLabel("Music filter")
            .accessibilityValue(filter?.title ?? "All music")
            .accessibilityIdentifier("music.artists.filter")
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func letterOption(_ value: String?, title: String) -> some View {
        Button {
            letter = value
        } label: {
            if letter == value { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }

    private func filterOption(_ value: MusicBrowseFilter?, title: String) -> some View {
        Button {
            filter = value
        } label: {
            if filter == value { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }

    private func artistList(_ sections: [MusicArtistDirectory.Section]) -> some View {
        List {
            ForEach(sections) { section in
                Section {
                    ForEach(section.entries) { entry in
                        NavigationLink(value: Route.musicArtist(entry.id)) {
                            HStack(spacing: AppTheme.Space.m) {
                                MusicCover(coverID: entry.coverID, size: 44, radius: 22, symbol: AppSymbol.artists)
                                Text(entry.artist.name)
                                    .font(.body)
                            }
                        }
                        .lobbyPanelRow(isFirst: entry.id == section.entries.first?.id, isLast: entry.id == section.entries.last?.id)
                        .accessibilityIdentifier("music.artist.\(entry.artist.name)")
                    }
                } header: {
                    Text(section.letter)
                        .lobbyPanelHeading()
                        .accessibilityLabel(section.letter == "#" ? "Numbers and symbols" : section.letter)
                        .accessibilityIdentifier("music.artists.section.\(section.letter)")
                }
            }
        }
        .lobbyReadableList()
    }
}
