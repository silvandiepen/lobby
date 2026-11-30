// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// The playback controls at the bottom of the library. The title opens its detail page.
struct MiniPlayer: View {
    let open: (Route) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let player = app.music.player
        if let track = player.currentTrack {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AppTheme.Space.l) {
                    details(track, player: player)
                        .frame(minWidth: 140, maxWidth: 235)
                    if player.book == nil { MusicFavouriteButton(id: track.id, kind: .track) }
                    transport(player, expanded: true)
                    MusicBarTimeline(player: player)
                        .frame(minWidth: 175)
                    volume(player)
                        .frame(width: 105)
                    RoutePickerButton()
                    controls(player, showsQueue: true)
                }
                VStack(spacing: AppTheme.Space.xs) {
                    HStack(spacing: AppTheme.Space.m) {
                        details(track, player: player)
                        transport(player, expanded: false)
                        controls(player, showsQueue: false)
                    }
                    MusicBarTimeline(player: player)
                }
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, AppTheme.Space.l)
            .padding(.vertical, AppTheme.Space.m)
            .lobbyPanel(cornerRadius: AppTheme.Radius.card)
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .padding(.horizontal, AppTheme.Space.m)
            .padding(.bottom, AppTheme.Space.s)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func details(_ track: MusicTrack, player: MusicPlayer) -> some View {
        let album = track.albumId.flatMap { app.music.album($0) }
        let title = album?.displayTitle(for: track) ?? track.title
        return Button {
            if let book = player.book {
                open(.musicBook(book.id))
            } else if let album {
                open(.musicAlbum(album.id))
            } else if let artist = track.artistIds.first {
                open(.musicArtist(artist))
            } else {
                open(.music(.songs))
            }
        } label: {
            HStack(spacing: AppTheme.Space.m) {
                MusicCover(coverID: player.currentCoverID, size: 44, radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(player.book.map { $0.title == track.title ? $0.credit ?? $0.title : $0.title } ?? track.artistCredit)
                        .font(.caption)
                        .foregroundStyle(.lobbySecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.lobbyRow)
        .accessibilityLabel("Now playing: \(title), \(track.artistCredit)")
        .accessibilityHint("Opens music details")
        .accessibilityIdentifier("music.mini")
    }

    private func transport(_ player: MusicPlayer, expanded: Bool) -> some View {
        HStack(spacing: AppTheme.Space.xs) {
            if expanded, player.book == nil {
                icon("shuffle", label: "Shuffle", selected: player.queue.isShuffled) {
                    player.setShuffled(!player.queue.isShuffled)
                }
                .accessibilityValue(player.queue.isShuffled ? "On" : "Off")
            }
            if expanded {
                icon(player.book == nil ? "backward.end.fill" : "gobackward.15",
                     label: player.book == nil ? "Previous" : "Back 15 seconds") {
                    if player.book == nil { player.previous() } else { player.skip(by: -15) }
                }
            }
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3.weight(.semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 40, height: 40)
                    .foregroundStyle(Color.lobbyProminentLabel(scheme))
                    .background(Color.lobbyProminentFill(scheme), in: Circle())
            }
            .buttonStyle(.lobbyIcon)
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("music.mini.play")
            icon(player.book == nil ? "forward.end.fill" : "goforward.30",
                 label: player.book == nil ? "Next" : "Forward 30 seconds") {
                if player.book == nil { player.next() } else { player.skip(by: 30) }
            }
            if expanded, player.book == nil {
                let repeatMode = player.queue.repeatMode
                icon(repeatMode == .one ? "repeat.1" : "repeat", label: "Repeat", selected: repeatMode != .off) {
                    player.setRepeat(repeatMode.next)
                }
                .accessibilityValue(repeatMode == .one ? "This song" : (repeatMode == .all ? "All" : "Off"))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func volume(_ player: MusicPlayer) -> some View {
        HStack(spacing: AppTheme.Space.xs) {
            Image(systemName: player.outputVolume == 0 ? "speaker.slash" : "speaker.wave.2")
                .accessibilityHidden(true)
            Slider(value: Binding(get: { player.outputVolume }, set: { player.setOutputVolume($0) }), in: 0...1)
                .tint(.primary)
                .accessibilityLabel("Playback volume")
        }
        .font(.caption)
    }

    private func controls(_ player: MusicPlayer, showsQueue: Bool) -> some View {
        icon(showsQueue ? "list.bullet" : "slider.horizontal.3",
             label: showsQueue ? (player.book == nil ? "Up Next" : "Chapters") : "Player Controls") {
            app.openPlayer(showingQueue: showsQueue)
        }
        .accessibilityIdentifier("music.mini.controls")
    }

    private func icon(_ symbol: String, label: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(selected ? Color.lobbyAccent(scheme) : .primary)
                .frame(width: 32, height: 36)
        }
        .buttonStyle(.lobbyIcon)
        .accessibilityLabel(label)
    }
}

private struct MusicBarTimeline: View {
    let player: MusicPlayer
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var preview: Double?
    private let thumbSize: CGFloat = 14

    var body: some View {
        let duration = player.timelineDuration
        let ready = duration.isFinite && duration > 0
        let limit = ready ? duration : 1
        let elapsed = max(0, min(ready ? preview ?? player.timelineElapsed : 0, limit))
        HStack(spacing: AppTheme.Space.s) {
            Text(MusicTime.clock(elapsed))
                .accessibilityHidden(true)
            rail(fraction: elapsed / limit, duration: limit)
                .frame(height: 32)
                .focusable(ready)
                .onKeyPress(.leftArrow) {
                    player.seekTimeline(to: max(0, elapsed - 5))
                    return .handled
                }
                .onKeyPress(.rightArrow) {
                    player.seekTimeline(to: min(limit, elapsed + 5))
                    return .handled
                }
                .disabled(!ready)
                .accessibilityRepresentation {
                    Slider(value: Binding(get: { elapsed }, set: { player.seekTimeline(to: $0) }), in: 0...limit)
                        .disabled(!ready)
                        .accessibilityLabel(player.book == nil ? "Track position" : "Story position")
                        .accessibilityValue(ready ? "\(MusicTime.clock(elapsed)) of \(MusicTime.clock(duration))" : "Duration unavailable")
                        .accessibilityIdentifier("music.mini.position")
                }
            Text(ready ? MusicTime.clock(duration) : "–")
                .accessibilityHidden(true)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.lobbySecondary)
        .onChange(of: player.book?.id ?? player.queue.current?.id) {
            preview = nil
        }
    }

    private func rail(fraction: Double, duration: Double) -> some View {
        GeometryReader { proxy in
            let travel = max(1, proxy.size.width - thumbSize)
            let radius = thumbSize / 2
            let progress = travel * fraction
            let railColor = (scheme == .dark ? Color.white : .black).opacity(contrast == .increased ? 0.64 : 0.42)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(railColor)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Color.lobbyAccent(scheme))
                            .frame(width: progress)
                    }
                    .frame(height: 6)
                    .padding(.horizontal, radius)
                Circle()
                    .fill(Color.lobbyProminentFill(scheme))
                    .frame(width: thumbSize, height: thumbSize)
                    .offset(x: progress)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { preview = min(1, max(0, ($0.location.x - radius) / travel)) * duration }
                    .onEnded {
                        player.seekTimeline(to: min(1, max(0, ($0.location.x - radius) / travel)) * duration)
                        preview = nil
                    }
            )
        }
    }
}
