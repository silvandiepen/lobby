// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// Keep the film's picture and colours on screen until its playback can start.
struct PlayerLoadingScreen: View {
    let model: PlayerModel
    let close: () -> Void

    var body: some View {
        if model.showsStartupArtwork {
            let item = model.request.item
            let artwork = item.artwork.still ?? item.artwork.backdrop
                ?? model.request.show?.artwork.backdrop ?? item.artwork.poster
            GeometryReader { proxy in
                let artworkWidth = min(1_280, proxy.size.width)
                if let app = model.playbackApp {
                    content
                        .background {
                            if let artwork {
                                ArtworkView(artwork: artwork, width: artworkWidth) { Color.clear }
                                    .frame(width: proxy.size.width, height: proxy.size.height)
                                    .clipped()
                                    .overlay {
                                        LinearGradient(colors: [.black.opacity(0.23), .black.opacity(0.9)],
                                                       startPoint: .top, endPoint: .bottom)
                                    }
                                    .opacity(0.72)
                                    .accessibilityHidden(true)
                            }
                        }
                        .artworkBackground(artwork, kids: model.isForKids)
                        .environment(app)
                } else {
                    content.background(Color.black)
                }
            }
            .ignoresSafeArea()
            .environment(\.colorScheme, .dark)
            .accessibilityIdentifier("player.loading")
        }
    }

    private var content: some View {
        VStack(spacing: AppTheme.Space.m) {
            Text(model.request.title)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            if let subtitle = model.request.subtitle {
                Text(subtitle).font(.headline)
            }
            if case .preparing(let progress?) = model.stage {
                ProgressView(value: progress).frame(maxWidth: 250)
            } else {
                ProgressView().controlSize(.large)
            }
            Text(status).font(.headline)
            Button(model.isForKids ? "Back" : "Cancel", action: close)
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("player.close")
        }
        .padding(AppTheme.Space.l)
        .foregroundStyle(.white)
        .tint(.white)
        .buttonBorderShape(.capsule)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var status: String {
        if case .preparing = model.stage {
            return model.isForKids ? "Almost ready" : "Getting the video ready"
        }
        return "Starting playback"
    }
}
