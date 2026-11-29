// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// "Lobby rests in 4:32": the big, friendly countdown of "Turn off with countdown" (D-077). A ring
/// that empties around the minutes and seconds, and a few words. In the last minute it turns warm
/// and tells the child to finish up. Calm: no flashing, no sound.
struct KidsTurnOffCard: View {
    let left: TimeInterval
    /// 1 at the start, 0 at the end.
    let fraction: Double
    @Environment(\.motion) private var motion

    private var isLast: Bool { left <= KidsTurnOffText.lastMinute }
    private var tint: Color { isLast ? KidsTheme.tab(.home) : KidsTheme.tab(.series) }

    #if os(tvOS)
    private let ring: CGFloat = 170
    private let numberSize: CGFloat = 64
    private let titleSize: CGFloat = 44
    private let hintSize: CGFloat = 30
    private let maxWidth: CGFloat = 900
    #else
    private let ring: CGFloat = 92
    private let numberSize: CGFloat = 34
    private let titleSize: CGFloat = 26
    private let hintSize: CGFloat = 16
    private let maxWidth: CGFloat = 520
    #endif

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: ring * 0.4, style: .continuous)
        return shape
            .fill(Color(red: 0.13, green: 0.07, blue: 0.28))
            .overlay(shape.strokeBorder(tint.opacity(isLast ? 0.9 : 0.35), lineWidth: 2))
    }

    var body: some View {
        HStack(spacing: ring * 0.22) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.22), lineWidth: ring * 0.12)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(tint, style: StrokeStyle(lineWidth: ring * 0.12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(motion.moves ? .linear(duration: 1) : nil, value: fraction)
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: numberSize, weight: .bold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
            }
            .frame(width: ring, height: ring)
            VStack(alignment: .leading, spacing: 4) {
                Text("Lobby rests in")
                    .font(.system(size: titleSize * 0.62, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                Text(KidsTurnOffText.clock(left))
                    .font(.system(size: titleSize * 1.9, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(KidsTurnOffText.hint(left: left))
                    .font(.system(size: hintSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(ring * 0.2)
        .frame(maxWidth: maxWidth)
        .background(card)
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(KidsTurnOffText.line(left: left))
        .accessibilityValue(KidsTurnOffText.hint(left: left))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("kids.turnOff")
    }
}

/// The countdown at the top of what the child sees, counting each second by the server's clock.
/// Nothing when none runs.
struct KidsTurnOffBanner: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let countdown = app.kidsControl.now?.countdown {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let other = app.remote.serverNowMs
                let left = app.kidsTurnOff.left(countdown, other: other)
                if left > 0 {
                    KidsTurnOffCard(left: left, fraction: app.kidsTurnOff.fraction(countdown, other: other))
                        .padding(.horizontal, KidsTheme.margin)
                        .padding(.top, AppTheme.Space.s)
                }
            }
        }
    }
}

/// Over a film or a story that goes on: only in the last minute, a clear reminder that it ends.
struct KidsPlayerCountdown: View {
    let model: PlayerModel

    var body: some View {
        if model.isForKids, let app = model.appModel, let countdown = app.kidsControl.now?.countdown {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let other = app.remote.serverNowMs
                let left = app.kidsTurnOff.left(countdown, other: other)
                if left > 0, left <= KidsTurnOffText.lastMinute {
                    KidsTurnOffCard(left: left, fraction: app.kidsTurnOff.fraction(countdown, other: other))
                        .padding(.horizontal, KidsTheme.margin)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
        }
    }
}
