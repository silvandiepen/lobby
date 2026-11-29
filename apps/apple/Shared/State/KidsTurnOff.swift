// SPDX-License-Identifier: MPL-2.0
import AVFoundation
import Foundation
import LobbyKit
import Observation

/// What a "Turn off with countdown" says (docs/decisions.md, D-077), in words and numbers.
enum KidsTurnOffText {
    /// "4:32", "0:07". Rounds up: it says 0:00 only at zero.
    static func clock(_ left: TimeInterval) -> String {
        let seconds = max(0, Int(left.rounded(.up)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// The last minute is the one that is special: the child is told to finish up.
    static let lastMinute: TimeInterval = 60

    static func line(left: TimeInterval) -> String { "Lobby rests in \(clock(left))" }

    static func hint(left: TimeInterval) -> String {
        left <= lastMinute ? "Almost time. Finish up and say goodbye!" : "Lobby is going to take a rest soon."
    }

    /// For a grown-up: "Turning off in 4:32".
    static func parent(left: TimeInterval) -> String { "Turning off in \(clock(left))" }

    /// The chips of the sheet and the choices of Siri, in minutes.
    static let minuteChoices = [1, 2, 5, 10, 15]
    static let defaultMinutes = 5
}

/// The server's clock for the countdown, and what happens at zero: the sound fades, the film
/// pauses, and the resting screen comes. The server's time is what the events and answers say,
/// plus the steady clock since, so a device whose own clock is wrong still counts down right.
@MainActor
@Observable
final class KidsTurnOffTimer {
    /// Server time minus this device's steady time, in milliseconds.
    @ObservationIgnored private var offsetMs: Double?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var following: KidsOffCountdown?
    @ObservationIgnored private var followingViewerID: String?
    /// How long the sound fades before zero.
    nonisolated static let fadeSeconds: Double = 2

    /// The server told what time it is.
    func note(serverTime: Int64) {
        guard serverTime > 0 else { return }
        offsetMs = Double(serverTime) - SteadyClock.nowMs()
    }

    /// The server's time now. Where it never said: the other live clock, else the device's own.
    func serverNowMs(other: Int64? = nil) -> Int64 {
        if let offsetMs { return Int64((offsetMs + SteadyClock.nowMs()).rounded()) }
        return other ?? Date().millisecondsSince1970
    }

    func left(_ countdown: KidsOffCountdown, other: Int64? = nil) -> TimeInterval {
        Double(countdown.endsAt - serverNowMs(other: other)) / 1000
    }

    /// 0...1 of the ring that is left; the circle runs from when it was set.
    func fraction(_ countdown: KidsOffCountdown, other: Int64? = nil) -> Double {
        let total = Double(countdown.endsAt - (countdown.setAt ?? countdown.endsAt - 5 * 60_000))
        guard total > 0 else { return 0 }
        return min(1, max(0, left(countdown, other: other) * 1000 / total))
    }

    // MARK: At zero

    /// Looks at the countdown that runs, and waits for its end. Called whenever what the child may
    /// do is heard again.
    func follow(_ app: AppModel) {
        if let trustedTime = app.kidsControl.offlineTrustedTimeMs { note(serverTime: trustedTime) }
        let viewerID = app.countdownViewerID
        let countdown = viewerID == nil ? nil : app.kidsControl.now?.countdown
        // The same one again: it is already being waited for, and its fade must not start over.
        if countdown == following, viewerID == followingViewerID, task != nil { return }
        task?.cancel()
        task = nil
        following = countdown
        followingViewerID = viewerID
        guard let countdown, let viewerID else { return }
        task = Task { [weak self, weak app] in
            var faded = false
            while !Task.isCancelled {
                guard let self, let app, app.countdownViewerID == viewerID else { return }
                let left = self.left(countdown, other: app.remote.serverNowMs)
                if left <= 0 { break }
                if left <= Self.fadeSeconds, !faded {
                    faded = true
                    await self.fadeOut(app, over: left)
                    continue
                }
                let wait = left > Self.fadeSeconds + 1 ? min(1, left - Self.fadeSeconds) : 0.1
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            }
            guard !Task.isCancelled, let app, app.countdownViewerID == viewerID else { return }
            await app.kidsTurnOffDue(countdown)
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        following = nil
        followingViewerID = nil
    }

    /// The last seconds: what plays goes quiet, so that zero is a calm end and not a cut.
    private func fadeOut(_ app: AppModel, over seconds: Double) async {
        let steps = 10
        let film = app.player?.player
        let filmVolume = film?.volume ?? 1
        let music = app.music.player
        async let sound: Void = music.fadeOut(over: seconds)
        for step in 1...steps {
            film?.volume = filmVolume * Float(steps - step) / Float(steps)
            do { try await Task.sleep(for: .seconds(seconds / Double(steps))) } catch {
                // The countdown was taken back: the sound comes back with it.
                film?.volume = filmVolume
                await music.restoreVolume()
                return
            }
        }
        await sound
        if !Task.isCancelled { film?.pause() }
        film?.volume = filmVolume
    }
}

extension AppModel {
    var countdownViewerID: String? {
        guard isKidsMode else { return nil }
        return device?.kidsProfileId ?? activeProfile?.id
    }

    /// Zero: Lobby rests, as the server says the same moment. Without waiting for it, so that a
    /// slow network or no network does not keep the child going.
    func kidsTurnOffDue(_ countdown: KidsOffCountdown) async {
        guard isKidsMode else { return }
        var resting = KidsNow(at: .resting(.override), until: countdown.until)
        resting.servedAt = nil
        kidsControl.heard(resting)
        await kidsModeChanged()
        music.player.restoreVolume()
    }
}
