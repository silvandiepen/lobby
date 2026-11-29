// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// What the kids screens show instead of the library when the plan says so: resting, only
/// listening, or asking a grown-up (docs/kids-control.md, §3). One calm page, the child's
/// picture, and when it opens again in a child's words.
struct KidsControlPage: View {
    let screen: KidsScreen
    @Environment(AppModel.self) private var app
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: AppTheme.Space.l) {
            Spacer(minLength: 0)
            if let profile = app.activeProfile {
                ProfileAvatar(profile: profile, size: 132)
                    .overlay(alignment: .bottomTrailing) { KidsDoorMark(size: 48).offset(x: 10, y: 6) }
                    .accessibilityHidden(true)
            }
            VStack(spacing: AppTheme.Space.s) {
                Text(title)
                    .font(.largeTitle.weight(.heavy))
                Text(screen.line(now: Date()))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            if case .asking(let asking) = screen { askingFooter(asking) }
            if case .resting(let resting) = screen, resting.canAsk { restingAsk(resting) }
            Spacer(minLength: 0)
        }
        .padding(AppTheme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The way out is only in the child's own menu, behind its picture: this page has no
        // other, so the picture is here too, where it is on every kids page.
        .overlay(alignment: .topTrailing) {
            KidsAvatar()
                .padding(.horizontal, KidsTheme.margin)
                .padding(.top, AppTheme.Space.s)
        }
        .background(KidsTheme.page(contrast).ignoresSafeArea())
        .foregroundStyle(.white)
    }

    /// The big "Ask Mum": even in Nothing, the child may ask; the grown-up can still say no.
    private func restingAsk(_ resting: KidsResting) -> some View {
        var wait = false
        if case .tooMany = resting.asked { wait = true }
        return Button(KidsAskText.button(app.kidsControl.askNames)) {
            Task { await app.askKidsFromRest() }
        }
        .buttonStyle(ProminentButtonStyle())
        .controlSize(.extraLarge)
        .frame(maxWidth: 420)
        .disabled(wait)
        .accessibilityIdentifier("kids-ask-from-rest")
    }

    private var title: String {
        switch screen {
        case .asking(.sending), .asking(.waiting): return app.kidsControl.askingText
        default: return screen.title
        }
    }

    @ViewBuilder
    private func askingFooter(_ asking: KidsAsking) -> some View {
        switch asking {
        case .sending, .waiting:
            ProgressView().controlSize(.large).tint(.white)
        case .declined, .noAnswer:
            Button("Try again") {
                Task { await app.askKidsAgain() }
            }
            .buttonStyle(ProminentButtonStyle())
            .disabled(Self.retryWait(asking, now: Date()) != nil)
        case .offline:
            EmptyView()
        }
    }

    static func retryWait(_ asking: KidsAsking, now: Date) -> TimeInterval? {
        guard case .noAnswer(let retryAt?) = asking, retryAt > now else { return nil }
        return retryAt.timeIntervalSince(now)
    }
}

/// The last minutes before a switch: a small calm line on top, no flashing, no sound.
struct KidsCountdown: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        // "Turn off with countdown" is the big one; the small line is for the schedule's switch.
        if app.kidsControl.now?.countdown != nil {
            KidsTurnOffBanner()
        } else {
            scheduled
        }
    }

    private var scheduled: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            if let left = app.kidsControl.countdown(at: context.date) {
                Text(KidsCountdownText.text(left: left, next: app.kidsControl.now?.next))
                    .font(.headline)
                    .padding(.horizontal, AppTheme.Space.m)
                    .padding(.vertical, AppTheme.Space.s)
                    .background(.ultraThinMaterial, in: Capsule())
                    .foregroundStyle(.white)
                    .padding(.top, AppTheme.Space.s)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }
}
