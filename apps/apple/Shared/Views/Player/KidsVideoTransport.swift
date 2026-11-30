// SPDX-License-Identifier: MPL-2.0
#if !os(tvOS)
import SwiftUI

/// The on-screen controls a child gets while watching on iPhone, iPad or Mac.
struct KidsVideoTransport: View {
    let model: PlayerModel
    let close: () -> Void
    @Environment(\.motion) private var motion
    @State private var showsControls = true

    var body: some View {
        if model.stage == .playing, !model.showsStartupArtwork, model.ending == nil {
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { showsControls.toggle() }
                    .accessibilityHidden(true)
                if showsControls || !model.isPlaying {
                    controls.transition(.opacity)
                }
            }
            .overlay(alignment: .topLeading) {
                KidsRoundButton(symbol: "xmark", label: "Close", size: 54, action: close)
                    .accessibilityIdentifier("player.close")
                    .padding(.leading, KidsTheme.margin)
                    .padding(.top, AppTheme.Space.m)
            }
            .animation(motion.animation(.change), value: showsControls)
            .task(id: showsControls && model.isPlaying) {
                guard showsControls, model.isPlaying else { return }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                showsControls = false
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("kids.video.player")
        }
    }

    private var controls: some View {
        VStack(spacing: AppTheme.Space.s) {
            Spacer(minLength: 0)
            HStack(spacing: AppTheme.Space.l) {
                KidsRoundButton(symbol: "gobackward.10", label: "Back 10 seconds", size: 56) {
                    model.skip(bySeconds: -10)
                }
                KidsRoundButton(
                    symbol: model.isPlaying ? "pause.fill" : "play.fill",
                    label: model.isPlaying ? "Pause" : "Play", size: 76
                ) {
                    showsControls = true
                    model.togglePlayback()
                }
                .accessibilityIdentifier("player.playPause")
                KidsRoundButton(symbol: "goforward.10", label: "Forward 10 seconds", size: 56) {
                    model.skip(bySeconds: 10)
                }
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                SkipIntroButton(model: model)
                PlayNextButton(model: model)
            }
            progress
        }
        .padding(.horizontal, KidsTheme.margin)
        .padding(.vertical, AppTheme.Space.m)
        .foregroundStyle(KidsTheme.words)
        .environment(\.colorScheme, .dark)
    }

    private var progress: some View {
        let elapsed = model.playbackPositionMs
        let duration = model.playbackDurationMs
        return VStack(alignment: .leading, spacing: AppTheme.Space.s) {
            Text(model.request.title)
                .font(.headline)
                .lineLimit(1)
            if let duration, duration > 0 {
                ProgressBar(fraction: min(1, Double(elapsed) / Double(duration)),
                            track: .white.opacity(0.25), fill: KidsTheme.tab(.movies), height: 8)
            }
            HStack {
                Text(MusicTime.clock(Double(elapsed) / 1_000))
                    .accessibilityIdentifier("player.elapsed")
                Spacer()
                if let duration {
                    Text(MusicTime.clock(Double(duration) / 1_000))
                        .accessibilityIdentifier("player.duration")
                }
            }
            .font(.subheadline.monospacedDigit())
        }
        .padding(AppTheme.Space.m)
        .background(Color.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("kids.video.timeline")
    }
}
#endif
