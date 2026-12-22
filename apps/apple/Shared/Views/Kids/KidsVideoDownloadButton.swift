// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// Short words and an explicit state for a child saving a film or episode.
struct KidsVideoDownloadButton: View {
    let item: Item
    @Environment(AppModel.self) private var app
    @State private var choosesQuality = false

    var body: some View {
        if let current = app.kidsDownloadableVideo(item.id) {
            let choices = app.downloadChoices(for: current)
            let status = app.downloadStatus(for: item.id)
            let action = status.actions.first { $0 != .remove }
            Group {
                if let action {
                    Button {
                        if action == .download, choices.count > 1 {
                            choosesQuality = true
                        } else {
                            Task { await app.performKidsDownload(action, itemID: item.id) }
                        }
                    } label: {
                        badge(status)
                    }
                    .buttonStyle(.lobbyPill)
                    .accessibilityHint(hint(for: action))
                } else if status.kind == .downloaded, choices.count > 1 {
                    Button { choosesQuality = true } label: { badge(status) }
                        .buttonStyle(.lobbyPill)
                        .accessibilityHint("Choose download quality")
                } else {
                    badge(status)
                }
            }
            .downloadQualityDialog(choices: choices, currentAssetID: app.downloads[item.id]?.assetID, isPresented: $choosesQuality) { assetID in
                Task { await app.performKidsDownload(.download, itemID: item.id, assetID: assetID) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("kids.download.\(item.title)")
        }
    }

    private func badge(_ status: DownloadStatus) -> some View {
        HStack(spacing: AppTheme.Space.s) {
            Image(systemName: status.symbol).accessibilityHidden(true)
            Text(caption(status))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let fraction = status.fraction, status.kind == .downloading {
                ProgressView(value: fraction)
                    .tint(KidsTheme.tab(.onHere))
                    .frame(width: 34)
                    .accessibilityHidden(true)
            }
        }
        .font(.headline.weight(.bold))
        .foregroundStyle(KidsTheme.words)
        .padding(.horizontal, AppTheme.Space.m)
        .frame(minHeight: 48)
        .background(Color.lobbySurface(.dark).opacity(0.94), in: Capsule())
        .contentShape(Capsule())
    }

    private func caption(_ status: DownloadStatus) -> String {
        switch status.kind {
        case .downloaded: "On Here"
        case .preparing, .queued: "Getting ready"
        case .paused, .failed: "Try download again"
        case .outOfDate: "Update download"
        default: status.label
        }
    }

    private func hint(for action: DownloadAction) -> String {
        switch action {
        case .download, .update: "Saves it so you can watch it from On Here."
        case .pause: "Pauses the download."
        case .resume: "Continues the download."
        case .remove: ""
        }
    }
}
