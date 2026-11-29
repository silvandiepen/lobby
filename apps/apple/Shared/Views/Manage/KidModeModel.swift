// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit
import Observation

/// Who may set a kid's mode from a quick place (Home, the viewer picker, Siri): a household admin
/// or a server admin, with a grown-up in front of the device, never the kids screens.
enum KidModeAccess {
    static func allows(isManager: Bool, isKidsMode: Bool) -> Bool { isManager && !isKidsMode }

    /// The kids a grown-up may set a mode for: none unless they may.
    static func kids(in profiles: [Profile], isManager: Bool, isKidsMode: Bool) -> [Profile] {
        allows(isManager: isManager, isKidsMode: isKidsMode) ? profiles.filter { $0.kids != nil } : []
    }
}

/// What the quick places say about a child's mode, in words.
enum KidModeText {
    /// "Only listening · until 14:00", "Resting", "Everything", "Asking…".
    static func status(_ now: KidsNow?) -> String {
        guard let now else { return "Kids viewer" }
        if now.at.waiting { return "Asking…" }
        let mode = modeName(now)
        // A countdown waits: "Everything · turning off at 14:05". Live views count it down instead.
        if let countdown = now.countdown {
            return "\(mode) · turning off at \(Date(millisecondsSince1970: countdown.endsAt).formatted(date: .omitted, time: .shortened))"
        }
        guard let until = now.until else { return mode }
        let end = Date(millisecondsSince1970: until)
        let parts = Calendar.current.dateComponents([.hour, .minute], from: end)
        if parts.hour == 0, parts.minute == 0 { return "\(mode) · until midnight" }
        return "\(mode) · until \(end.formatted(date: .omitted, time: .shortened))"
    }

    /// "Everything", "Only listening", "Resting".
    static func modeName(_ now: KidsNow?) -> String {
        switch now?.at.effectiveMode {
        case .everything: "Everything"
        case .ask: "Ask first"
        case .listening: "Only listening"
        case .nothing, .unknown, nil: "Resting"
        }
    }

    /// The mode buttons, in the order of the sheet.
    static let modes: [KidsMode] = [.everything, .ask, .listening, .nothing]
}

/// How long a mode set from the quick sheet holds.
enum KidModeLength: Hashable, Identifiable, CaseIterable {
    case halfHour, hour, twoHours, nextSwitch, tonight, untilTime

    var id: Self { self }

    var title: String {
        switch self {
        case .halfHour: "30 min"
        case .hour: "1 hour"
        case .twoHours: "2 hours"
        case .nextSwitch: "Next switch"
        case .tonight: "Until tonight"
        case .untilTime: "Until…"
        }
    }
}

/// What the quick sheet asks of the server: the existing plan and override calls of `LobbyClient`.
struct KidModePort {
    var plan: @MainActor () async throws -> KidsPlanView
    var override: @MainActor (KidsMode, KidsLength?) async throws -> KidsPlanView
    var endOverride: @MainActor () async throws -> KidsPlanView
    var setPlan: @MainActor (KidsPlan) async throws -> KidsPlanView
    /// "Turn off in 5 minutes": seconds to zero, and how long it then stays off.
    var countdown: @MainActor (Int, KidsLength?) async throws -> KidsPlanView = { _, _ in throw CancellationError() }
    var cancelCountdown: @MainActor () async throws -> KidsPlanView = { throw CancellationError() }
    var finishCountdown: @MainActor () async throws -> KidsPlanView = { throw CancellationError() }

    @MainActor
    static func live(app: AppModel, profileID: String) -> KidModePort {
        // `asManager` finds the server first: it also works from Siri, before the app was in front.
        return KidModePort(
            plan: { try await app.asManager { try await $0.kidsPlan(profileID: profileID) } },
            override: { mode, length in try await app.asManager { try await $0.setKidsOverride(mode, length: length, profileID: profileID) } },
            endOverride: { try await app.asManager { try await $0.endKidsOverride(profileID: profileID) } },
            setPlan: { plan in try await app.asManager { try await $0.setKidsPlan(plan, profileID: profileID) } },
            countdown: { seconds, length in
                try await app.asManager { try await $0.setKidsCountdown(seconds: seconds, length: length, profileID: profileID) }
            },
            cancelCountdown: { try await app.asManager { try await $0.cancelKidsCountdown(profileID: profileID) } },
            finishCountdown: { try await app.asManager { try await $0.finishKidsCountdown(profileID: profileID) } })
    }
}

/// The quick sheet of one child: what holds now, the four modes, how long, and back to the
/// schedule. One tap on a mode applies it with the chosen length (until the next switch, unless
/// changed).
@MainActor
@Observable
final class KidModeModel {
    let profileID: String
    let name: String
    /// What holds now: the glance first, then what the server answered last.
    private(set) var now: KidsNow?
    /// The child's plan, once loaded, for the basics (music, lock).
    private(set) var plan: KidsPlan?
    /// The length the grown-up picked; none yet means the default (`length`).
    private var picked: KidModeLength?
    /// The server said the plan has no next switch (an override hides it from the glance).
    private var knowsNoNextSwitch = false
    var untilTime: Date
    private(set) var isBusy = false
    var problem: String?
    /// The mode that was set last, for a moment of feedback.
    private(set) var lastSet: KidsMode?

    private let isAllowed: Bool
    private let port: KidModePort
    private let clock: () -> Date
    private let changed: (KidsNow) -> Void

    init(
        profileID: String, name: String, now: KidsNow?, isAllowed: Bool, port: KidModePort,
        clock: @escaping () -> Date = Date.init, changed: @escaping (KidsNow) -> Void = { _ in }
    ) {
        self.profileID = profileID
        self.name = name
        self.now = now
        self.isAllowed = isAllowed
        self.port = port
        self.clock = clock
        self.changed = changed
        untilTime = clock().addingTimeInterval(3600)
    }

    var canSet: Bool { isAllowed }

    /// Whether the plan switches again, so that "Next switch" means something. Without an
    /// override the glance's end is the next switch; with one, the server tells on the first try.
    var hasNextSwitch: Bool {
        if knowsNoNextSwitch { return false }
        guard let now, !hasOverride else { return true }
        guard let until = now.until else { return false }
        let remaining = Date(millisecondsSince1970: until).timeIntervalSince(clock())
        return remaining > 0 && remaining <= 86_400
    }

    /// The default is until the next switch; when there is none, until tonight.
    var length: KidModeLength {
        get {
            if let picked, picked != .nextSwitch || hasNextSwitch { return picked }
            return hasNextSwitch ? .nextSwitch : .tonight
        }
        set { picked = newValue }
    }

    /// The chips of the sheet, in order. "Next switch" only where there is one.
    var lengthChoices: [KidModeLength] {
        KidModeLength.allCases.filter { $0 != .nextSwitch || hasNextSwitch }
    }
    var hasOverride: Bool { now?.at.reason == .override }
    var status: String { KidModeText.status(now) }

    /// The length as the server takes it. A time that has passed today means that time tomorrow.
    var resolvedLength: KidsLength { resolvedLength(at: clock()) }

    private func resolvedLength(at now: Date) -> KidsLength {
        switch length {
        case .halfHour: .minutes(30)
        case .hour: .minutes(60)
        case .twoHours: .minutes(120)
        case .nextSwitch: .nextSwitch
        case .tonight: Self.boundedLength(ending: Self.endOfDay(now), after: now)
        case .untilTime: Self.boundedLength(ending: Self.next(time: untilTime, after: now), after: now)
        }
    }

    static func boundedLength(ending end: Date, after now: Date) -> KidsLength {
        end.timeIntervalSince(now) > 86_400 ? .minutes(1_440) : .until(end)
    }

    /// Local midnight that ends the day of `date`.
    static func endOfDay(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: date, matching: DateComponents(hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime) ?? date.addingTimeInterval(3600)
    }

    static func next(time: Date, after now: Date, calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime) ?? time
    }

    /// One tap: this mode, for the chosen length.
    func set(_ mode: KidsMode) async {
        guard guarded() else { return }
        await act {
            do {
                return try await self.port.override(mode, self.resolvedLength)
            } catch LobbyError.conflict where self.length == .nextSwitch {
                // No switch fits in the override window. Keep the app's default of tonight.
                self.knowsNoNextSwitch = true
                let now = self.clock()
                return try await self.port.override(mode, Self.boundedLength(ending: Self.endOfDay(now), after: now))
            }
        }
        if problem == nil { lastSet = mode }
    }

    // MARK: Turn off with countdown

    /// The countdown that runs for this child, if any.
    var countdown: KidsOffCountdown? { now?.countdown }

    /// The minutes the chips of the countdown hold; five is the default.
    var countdownMinutes = KidsTurnOffText.defaultMinutes
    /// "Other…": the grown-up chose their own number of minutes.
    var isCustomCountdown = false

    /// Turns Lobby off after `minutes`, for the chosen length (until the next switch, unless changed;
    /// until tonight where the plan does not switch again).
    func turnOff(inMinutes minutes: Int) async {
        guard guarded() else { return }
        await act {
            let seconds = minutes * 60
            let due = self.clock().addingTimeInterval(Double(seconds))
            do {
                return try await self.port.countdown(seconds, self.resolvedLength(at: due))
            } catch LobbyError.conflict where self.length == .nextSwitch {
                self.knowsNoNextSwitch = true
                return try await self.port.countdown(seconds, Self.boundedLength(ending: Self.endOfDay(due), after: due))
            }
        }
        if problem == nil { lastSet = .nothing }
    }

    /// Takes the countdown back: Lobby stays as it is.
    func cancelCountdown() async {
        guard guarded() else { return }
        await act { try await self.port.cancelCountdown() }
    }

    /// "Now": turns off at once, for as long as the countdown said.
    func turnOffNow() async {
        guard guarded() else { return }
        await act { try await self.port.finishCountdown() }
        if problem == nil { lastSet = .nothing }
    }

    func backToSchedule() async {
        guard guarded() else { return }
        await act { try await self.port.endOverride() }
        if problem == nil { lastSet = nil }
    }

    func loadPlan() async {
        guard isAllowed, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let view = try await port.plan()
            plan = view.plan
            now = view.now
        } catch {
            problem = error.localizedDescription
        }
    }

    /// What the live channel or a fresh glance says now.
    func heard(_ now: KidsNow) { self.now = now }

    func setMusic(_ on: Bool) async { await change { $0.music = on } }
    func setLock(_ on: Bool) async { await change { $0.lockToLobby = on } }

    private func change(_ edit: (inout KidsPlan) -> Void) async {
        guard guarded(), var edited = plan else { return }
        edit(&edited)
        let plan = edited
        await act { try await self.port.setPlan(plan) }
    }

    private func guarded() -> Bool {
        guard isAllowed else {
            problem = "Only a grown-up who manages this household can do this."
            return false
        }
        return !isBusy
    }

    private func act(_ work: () async throws -> KidsPlanView) async {
        isBusy = true
        defer { isBusy = false }
        problem = nil
        do {
            let view = try await work()
            now = view.now
            plan = view.plan
            changed(view.now)
        } catch {
            problem = error.localizedDescription
        }
    }
}

/// What a Siri or Shortcuts request for a kid's mode resolves to.
enum KidModeIntentError: Error, Equatable {
    case notAnAdmin
    case noSuchKid
}

enum KidModeIntentResolver {
    /// The kid a request means: by id, else by name (without regard to case). Only for a grown-up
    /// who may.
    static func resolve(_ reference: String, in profiles: [Profile], isManager: Bool, isKidsMode: Bool) throws -> Profile {
        guard KidModeAccess.allows(isManager: isManager, isKidsMode: isKidsMode) else { throw KidModeIntentError.notAnAdmin }
        let kids = KidModeAccess.kids(in: profiles, isManager: isManager, isKidsMode: isKidsMode)
        if let found = kids.first(where: { $0.id == reference })
            ?? kids.first(where: { $0.name.compare(reference, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame })
        {
            return found
        }
        throw KidModeIntentError.noSuchKid
    }

    /// "30 minutes", "1 hour", "2 hours", else until the next switch.
    static func length(minutes: Int?) -> KidsLength {
        minutes.map { .minutes($0) } ?? .nextSwitch
    }
}

extension AppModel {
    /// A grown-up with the device in front, who manages this household or the server.
    var canSetKidModes: Bool { KidModeAccess.allows(isManager: isManager, isKidsMode: isKidsMode) }

    /// The kids of this household a mode may be set for from here.
    var kidsToSet: [Profile] { KidModeAccess.kids(in: profiles, isManager: isManager, isKidsMode: isKidsMode) }

    /// The quick sheet's model for one child, on the existing override calls.
    func kidModeModel(for profile: Profile) -> KidModeModel {
        KidModeModel(
            profileID: profile.id, name: profile.name, now: kidsGlances[profile.id], isAllowed: canSetKidModes,
            port: .live(app: self, profileID: profile.id),
            changed: { [weak self] now in self?.heardKidsGlance(now, profileID: profile.id) })
    }
}
