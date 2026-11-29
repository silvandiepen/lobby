// SPDX-License-Identifier: MPL-2.0
import Foundation

/// When and what a kids viewer may do (docs/api.md, Kids control; docs/kids-control.md).

/// In the order of strictness: each one allows less than the one before. A mode this build does
/// not know is as strict as Nothing.
public enum KidsMode: OpenStringEnum {
    case everything, ask, listening, nothing
    case unknown(String)

    public static let knownCases: [KidsMode] = [.everything, .ask, .listening, .nothing]

    public var rawValue: String {
        switch self {
        case .everything: "everything"
        case .ask: "ask"
        case .listening: "listening"
        case .nothing: "nothing"
        case .unknown(let raw): raw
        }
    }

    /// 0 for Everything, 3 for Nothing and for what this build does not know.
    public var strictness: Int {
        switch self {
        case .everything: 0
        case .ask: 1
        case .listening: 2
        case .nothing, .unknown: 3
        }
    }

    /// The stricter of the two.
    public func stricter(_ other: KidsMode) -> KidsMode {
        other.strictness > strictness ? other : self
    }
}

/// What a place says: a mode, or "as schedule" for a place that changes nothing, such as home
/// (docs/decisions.md, D-069). A value this build does not know is as strict as Nothing.
public enum KidsPlaceMode: OpenStringEnum {
    case asSchedule, everything, ask, listening, nothing
    case unknown(String)

    public static let knownCases: [KidsPlaceMode] = [.asSchedule, .everything, .ask, .listening, .nothing]

    public init(_ mode: KidsMode) {
        self = Self(mode.rawValue)
    }

    public var rawValue: String {
        switch self {
        case .asSchedule: "schedule"
        case .everything: "everything"
        case .ask: "ask"
        case .listening: "listening"
        case .nothing: "nothing"
        case .unknown(let raw): raw
        }
    }

    /// The mode the place holds inside it; nil for a place as schedule.
    public var mode: KidsMode? {
        self == .asSchedule ? nil : KidsMode(rawValue)
    }
}

/// What holds where the device cannot tell which place it is in, when a grown-up chose it: the
/// strictest place, or a mode. No choice (nil) is "as schedule": the places do not apply
/// (docs/decisions.md, D-069). A value this build does not know is as strict as Nothing.
public enum KidsPlaceUnknown: OpenStringEnum {
    case strictestPlace, everything, ask, listening, nothing
    case unknown(String)

    public static let knownCases: [KidsPlaceUnknown] = [.strictestPlace, .everything, .ask, .listening, .nothing]

    public init(_ mode: KidsMode) {
        self = Self(mode.rawValue)
    }

    public var rawValue: String {
        switch self {
        case .strictestPlace: "strictest"
        case .everything: "everything"
        case .ask: "ask"
        case .listening: "listening"
        case .nothing: "nothing"
        case .unknown(let raw): raw
        }
    }

    /// The mode it names; nil for the strictest place, which is worked out from the places.
    public var mode: KidsMode? {
        self == .strictestPlace ? nil : KidsMode(rawValue)
    }
}

public enum KidsAnswerMode: String, Codable, Hashable, Sendable {
    case everything, listening
}

public enum KidsAskStyle: String, Codable, Hashable, Sendable {
    /// The app only asks, and opens with what a grown-up answers.
    case open
    /// Browsing and listening are free; video is asked per title.
    case title
}

/// A time of the week with a mode. Days 1 (Monday) to 7; local times "HH:MM".
public struct KidsPlanBlock: Codable, Hashable, Sendable {
    public var days: [Int]
    public var start: String
    /// "24:00" for midnight. At or before `start`: it goes on into the next day.
    public var end: String
    public var mode: KidsMode
    public var label: String?

    public init(days: [Int], start: String, end: String, mode: KidsMode, label: String? = nil) {
        self.days = days
        self.start = start
        self.end = end
        self.mode = mode
        self.label = label
    }
}

/// A place a grown-up drew on a map. Only the child's device looks whether it is inside, and
/// never tells where it is.
public struct KidsPlace: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var radiusMeters: Double
    public var mode: KidsPlaceMode

    public init(id: String, name: String, latitude: Double, longitude: Double, radiusMeters: Double, mode: KidsPlaceMode) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.radiusMeters = radiusMeters
        self.mode = mode
    }
}

public struct KidsScreenTime: Codable, Hashable, Sendable {
    /// Video minutes a day, Monday to Friday; nil: no limit.
    public var weekdayMinutes: Int?
    public var weekendMinutes: Int?
    /// `.listening` or `.nothing`.
    public var whenOut: KidsMode

    public init(weekdayMinutes: Int?, weekendMinutes: Int?, whenOut: KidsMode = .listening) {
        self.weekdayMinutes = weekdayMinutes
        self.weekendMinutes = weekendMinutes
        self.whenOut = whenOut
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        // Null, not left out: the server reads a missing limit as none too, but says so.
        try container.encode(weekdayMinutes, forKey: .weekdayMinutes)
        try container.encode(weekendMinutes, forKey: .weekendMinutes)
        try container.encode(whenOut, forKey: .whenOut)
    }
}

/// A kids viewer's plan. What a server leaves out is as in no plan.
public struct KidsPlan: Codable, Hashable, Sendable {
    public var defaultMode: KidsMode
    public var blocks: [KidsPlanBlock]
    public var askStyle: KidsAskStyle
    /// The household's music and audiobooks, where the mode allows listening.
    public var music: Bool
    public var screenTime: KidsScreenTime?
    /// The mode away from the home network; nil: no rule.
    public var away: KidsMode?
    public var places: [KidsPlace]
    /// When the device cannot tell where it is; nil: as schedule, the places do not apply.
    public var whenPlaceUnknown: KidsPlaceUnknown?
    /// Grown-ups' devices that are asked; empty: all who may decide. The server works it out
    /// from `askers`.
    public var askDevices: [String]
    /// Who gets asked: grown-up viewers and their devices. Empty: every admin device of the
    /// household, named by all its grown-up viewers.
    public var askers: [KidsAsker]
    /// The music libraries the child hears; nil: all of them.
    public var musicSourceIds: [String]?
    /// Lock the child's iPhone or iPad to Lobby in kids mode: every other app shielded. A
    /// grown-up can say otherwise for one device (`KidsLockDevice.choice`).
    public var lockToLobby: Bool

    /// As before there were plans.
    /// As before there were plans, with music on: everything is on unless a grown-up turns it off.
    public static let none = KidsPlan()

    public init(
        defaultMode: KidsMode = .everything, blocks: [KidsPlanBlock] = [], askStyle: KidsAskStyle = .open,
        music: Bool = true, screenTime: KidsScreenTime? = nil, away: KidsMode? = nil, places: [KidsPlace] = [],
        whenPlaceUnknown: KidsPlaceUnknown? = nil, askDevices: [String] = [], askers: [KidsAsker] = [], musicSourceIds: [String]? = nil,
        lockToLobby: Bool = false
    ) {
        self.defaultMode = defaultMode
        self.blocks = blocks
        self.askStyle = askStyle
        self.music = music
        self.screenTime = screenTime
        self.away = away
        self.places = places
        self.whenPlaceUnknown = whenPlaceUnknown
        self.askDevices = askDevices
        self.askers = askers
        self.musicSourceIds = musicSourceIds
        self.lockToLobby = lockToLobby
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultMode = try c.decodeIfPresent(KidsMode.self, forKey: .defaultMode) ?? .everything
        blocks = try c.decodeIfPresent([KidsPlanBlock].self, forKey: .blocks) ?? []
        askStyle = (try? c.decodeIfPresent(KidsAskStyle.self, forKey: .askStyle)) ?? .open
        music = try c.decodeIfPresent(Bool.self, forKey: .music) ?? true
        screenTime = try c.decodeIfPresent(KidsScreenTime.self, forKey: .screenTime)
        away = try c.decodeIfPresent(KidsMode.self, forKey: .away)
        places = try c.decodeIfPresent([KidsPlace].self, forKey: .places) ?? []
        whenPlaceUnknown = try c.decodeIfPresent(KidsPlaceUnknown.self, forKey: .whenPlaceUnknown)
        askDevices = try c.decodeIfPresent([String].self, forKey: .askDevices) ?? []
        askers = try c.decodeIfPresent([KidsAsker].self, forKey: .askers) ?? []
        musicSourceIds = try c.decodeIfPresent([String].self, forKey: .musicSourceIds)
        lockToLobby = try c.decodeIfPresent(Bool.self, forKey: .lockToLobby) ?? false
    }

    /// The strictest mode the plan names anywhere: what holds when nothing more is known.
    public var strictest: KidsMode {
        var mode = defaultMode
        for block in blocks { mode = mode.stricter(block.mode) }
        if let place = strictestPlace { mode = mode.stricter(place) }
        if let away { mode = mode.stricter(away) }
        // The strictest place names no mode of its own: the places are counted already.
        if let unknown = whenPlaceUnknown?.mode { mode = mode.stricter(unknown) }
        if let screenTime { mode = mode.stricter(screenTime.whenOut) }
        return mode
    }

    /// The strictest mode the places name; nil when none names one (all as schedule, or none).
    public var strictestPlace: KidsMode? {
        places.compactMap(\.mode.mode).reduce(nil) { $0?.stricter($1) ?? $1 }
    }
}

/// A grown-up who is asked, and the devices that are theirs.
public struct KidsAsker: Codable, Hashable, Sendable {
    public var profileId: String
    public var deviceIds: [String]

    public init(profileId: String, deviceIds: [String]) {
        self.profileId = profileId
        self.deviceIds = deviceIds
    }
}

/// A music library of the household.
public struct KidsMusicLibrary: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var hint: String?
    /// A manager marked this folder for the children. Nil from a server from before that.
    public var kids: Bool?
    public var isForKids: Bool { kids ?? false }

    public init(id: String, name: String, hint: String? = nil, kids: Bool? = nil) {
        self.id = id
        self.name = name
        self.hint = hint
        self.kids = kids
    }
}

extension KidsMusicLibrary {
    /// Whether a child hears only the music folders marked for the children: the household has
    /// some, and a grown-up did not choose the child's music libraries by hand (D-073).
    public static func hearsOnlyKidsMusic(chosen: [String]?, libraries: [KidsMusicLibrary]) -> Bool {
        chosen == nil && libraries.contains(where: \.isForKids)
    }
}

/// A grown-up viewer of the household, who can be asked.
public struct KidsGrownUp: Codable, Hashable, Sendable, Identifiable {
    public var profileId: String
    public var name: String
    public var id: String { profileId }

    public init(profileId: String, name: String) {
        self.profileId = profileId
        self.name = name
    }
}

/// A device that may decide for the child.
public struct KidsAdminDevice: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct KidsOverride: Codable, Hashable, Sendable {
    public var mode: KidsMode
    public var until: Int64
    public var setBy: String
    public var setAt: Int64

    public init(mode: KidsMode, until: Int64, setBy: String = "", setAt: Int64 = 0) {
        self.mode = mode
        self.until = until
        self.setBy = setBy
        self.setAt = setAt
    }
}

/// "Turn off in 5 minutes": Lobby goes to Nothing at `endsAt` and stays so until `until`
/// (milliseconds, the server's time). Until then the plan holds as it did.
public struct KidsOffCountdown: Codable, Hashable, Sendable {
    public var endsAt: Int64
    public var until: Int64
    /// When it was set: the ring's full circle runs from here.
    public var setAt: Int64?

    public init(endsAt: Int64, until: Int64, setAt: Int64? = nil) {
        self.endsAt = endsAt
        self.until = until
        self.setAt = setAt
    }
}

/// A grown-up's answer to Ask first, while it runs.
public struct KidsGrant: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var mode: KidsAnswerMode
    /// Only this title; nil: the whole app.
    public var itemId: String?
    public var until: Int64
    public var by: String
    public var at: Int64
    /// An answer to an open request made while Lobby is resting.
    public var lifts: Bool?

    public init(id: String, mode: KidsAnswerMode, itemId: String? = nil, until: Int64, by: String = "", at: Int64 = 0, lifts: Bool? = nil) {
        self.id = id
        self.mode = mode
        self.itemId = itemId
        self.until = until
        self.by = by
        self.at = at
        self.lifts = lifts
    }
}

public enum KidsReason: OpenStringEnum {
    case `default`, schedule, away, place, placeUnknown, screenTime, override
    /// Worked out on this device without the server: its copy of the plan ran out, or there is
    /// none. Never sent by the server.
    case offline
    case unknown(String)

    public static let knownCases: [KidsReason] = [
        .default, .schedule, .away, .place, .placeUnknown, .screenTime, .override, .offline,
    ]

    public var rawValue: String {
        switch self {
        case .default: "default"
        case .schedule: "schedule"
        case .away: "away"
        case .place: "place"
        case .placeUnknown: "placeUnknown"
        case .screenTime: "screenTime"
        case .override: "override"
        case .offline: "offline"
        case .unknown(let raw): raw
        }
    }
}

public enum KidsVideo: String, Codable, Hashable, Sendable {
    case all, titles, none

    /// One this build does not know is none.
    public init(from decoder: any Decoder) throws {
        self = KidsVideo(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .none
    }
}

/// What a kids viewer may do at a moment.
public struct KidsModeAt: Codable, Hashable, Sendable {
    public var mode: KidsMode
    public var reason: KidsReason
    /// The block's label or the place's name, when that is the reason.
    public var detail: String?
    public var browse: Bool
    public var video: KidsVideo
    public var titles: [String]
    public var listening: Bool
    /// Ask to open, and no answer runs: the app only asks.
    public var waiting: Bool
    public var grantId: String?

    public init(
        mode: KidsMode, reason: KidsReason, detail: String? = nil, browse: Bool, video: KidsVideo,
        titles: [String] = [], listening: Bool, waiting: Bool = false, grantId: String? = nil
    ) {
        self.mode = mode
        self.reason = reason
        self.detail = detail
        self.browse = browse
        self.video = video
        self.titles = titles
        self.listening = listening
        self.waiting = waiting
        self.grantId = grantId
    }

    /// Nothing at all: the resting screen.
    public static func resting(_ reason: KidsReason) -> KidsModeAt {
        KidsModeAt(mode: .nothing, reason: reason, browse: false, video: .none, listening: false)
    }

    /// Whether two moments allow the same.
    public func allowsSame(as other: KidsModeAt) -> Bool {
        mode == other.mode && browse == other.browse && video == other.video && listening == other.listening
            && waiting == other.waiting && titles == other.titles
    }

    /// Whether video of this title may play: all video, or a title (or what it is inside of)
    /// that an answer allowed.
    public func allowsVideo(of itemIDs: [String]) -> Bool {
        switch video {
        case .all: true
        case .titles: itemIDs.contains { titles.contains($0) }
        case .none: false
        }
    }

    /// What the viewer can do after applying a grant that lifts Nothing.
    public var effectiveMode: KidsMode {
        guard mode == .nothing, grantId != nil else { return mode }
        if video == .all { return .everything }
        return listening ? .listening : .nothing
    }

    /// Nothing may be done but rest (or ask).
    public var isResting: Bool { !browse && !listening && video == .none }
}

/// What a kids viewer may do now, until when, and what comes then.
public struct KidsNow: Codable, Hashable, Sendable {
    public struct ScreenTimeToday: Codable, Hashable, Sendable {
        public var day: String
        public var limitMinutes: Int?
        public var usedSeconds: Double

        public init(day: String, limitMinutes: Int?, usedSeconds: Double) {
            self.day = day
            self.limitMinutes = limitMinutes
            self.usedSeconds = usedSeconds
        }
    }

    public var at: KidsModeAt
    /// When this changes by the clock, in milliseconds; nil: not within a week.
    public var until: Int64?
    public var next: KidsModeAt?
    public var screenTime: ScreenTimeToday?
    /// A countdown that has not run out: when Lobby turns off. Nil: none.
    public var countdown: KidsOffCountdown?
    /// The server's time when this was said (the event's `serverTime`), in milliseconds; not part of
    /// what is sent. For a device that works out how long is left by the server's clock, not its own.
    public var servedAt: Int64?

    public init(
        at: KidsModeAt, until: Int64? = nil, next: KidsModeAt? = nil, screenTime: ScreenTimeToday? = nil,
        countdown: KidsOffCountdown? = nil
    ) {
        self.at = at
        self.until = until
        self.next = next
        self.screenTime = screenTime
        self.countdown = countdown
    }

    // The server sends one flat object: the moment's fields with `until`, `next`, `screenTime`, `countdown`.
    private enum CodingKeys: String, CodingKey { case until, next, screenTime, countdown }

    public init(from decoder: any Decoder) throws {
        at = try KidsModeAt(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        until = try c.decodeIfPresent(Int64.self, forKey: .until)
        next = try c.decodeIfPresent(KidsModeAt.self, forKey: .next)
        screenTime = try c.decodeIfPresent(ScreenTimeToday.self, forKey: .screenTime)
        countdown = try c.decodeIfPresent(KidsOffCountdown.self, forKey: .countdown)
    }

    public func encode(to encoder: any Encoder) throws {
        try at.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(until, forKey: .until)
        try c.encodeIfPresent(next, forKey: .next)
        try c.encodeIfPresent(screenTime, forKey: .screenTime)
        try c.encodeIfPresent(countdown, forKey: .countdown)
    }
}

public enum KidsRequestKind: String, Codable, Hashable, Sendable {
    case open, title
}

public enum KidsRequestState: String, Codable, Hashable, Sendable {
    case waiting, allowed, declined, expired, cancelled

    /// One this build does not know is over.
    public init(from decoder: any Decoder) throws {
        self = KidsRequestState(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .cancelled
    }
}

public enum KidsAnswer: String, Codable, Hashable, Sendable {
    case watch, listen, no
}

/// A child's question to its grown-ups.
public struct KidsRequest: Codable, Hashable, Sendable, Identifiable {
    public struct Viewer: Codable, Hashable, Sendable {
        public var name: String
        public var avatar: String?
        public var color: String

        public init(name: String, avatar: String? = nil, color: String) {
            self.name = name
            self.avatar = avatar
            self.color = color
        }
    }

    public struct Title: Codable, Hashable, Sendable {
        public var id: String
        public var title: String
    }

    public var id: String
    public var profileId: String
    public var deviceId: String
    public var kind: KidsRequestKind
    public var itemId: String?
    public var state: KidsRequestState
    public var createdAt: Int64
    public var expiresAt: Int64
    public var answer: KidsAnswer?
    public var answeredBy: String?
    public var answeredAt: Int64?
    public var grantId: String?
    /// For the grown-ups: who asks, and for what.
    public var viewer: Viewer?
    public var title: Title?
    /// Who answered, as the household calls them.
    public var answeredByName: String?
    /// What the answer gave.
    public var grant: Grant?

    public struct Grant: Codable, Hashable, Sendable {
        public var mode: KidsAnswerMode
        public var until: Int64
        public var itemId: String?

        public init(mode: KidsAnswerMode, until: Int64, itemId: String? = nil) {
            self.mode = mode
            self.until = until
            self.itemId = itemId
        }
    }

    public init(
        id: String, profileId: String, deviceId: String, kind: KidsRequestKind, itemId: String? = nil, state: KidsRequestState,
        createdAt: Int64, expiresAt: Int64, answer: KidsAnswer? = nil, answeredBy: String? = nil, answeredAt: Int64? = nil,
        grantId: String? = nil, viewer: Viewer? = nil, title: Title? = nil, answeredByName: String? = nil, grant: Grant? = nil
    ) {
        self.id = id
        self.profileId = profileId
        self.deviceId = deviceId
        self.kind = kind
        self.itemId = itemId
        self.state = state
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.answer = answer
        self.answeredBy = answeredBy
        self.answeredAt = answeredAt
        self.grantId = grantId
        self.viewer = viewer
        self.title = title
        self.answeredByName = answeredByName
        self.grant = grant
    }
}

/// The plan as the server signed it for this device, to hold offline.
public struct SignedKidsPlan: Codable, Hashable, Sendable {
    public var payload: String
    public var signature: String

    public init(payload: String, signature: String) {
        self.payload = payload
        self.signature = signature
    }
}

/// What is inside a signed plan.
public struct KidsPlanCopy: Codable, Hashable, Sendable {
    public struct ScreenTime: Codable, Hashable, Sendable {
        public var day: String
        public var seconds: Double
    }

    public var v: Int
    public var profileId: String
    public var deviceId: String
    public var issuedAt: Int64
    public var validUntil: Int64
    public var timeZone: String
    public var plan: KidsPlan
    public var override: KidsOverride?
    /// A switch to Nothing that is due. Nil from a server from before countdowns.
    public var countdown: KidsOffCountdown?
    public var grants: [KidsGrant]
    public var screenTime: ScreenTime
    /// Whether this device locks itself to Lobby in kids mode. Nil from a server from before the lock.
    public var lock: Bool?
}

/// Whether a device is to be locked to Lobby while the child is in front, and why.
public struct KidsLockWish: Codable, Hashable, Sendable {
    public enum Source: String, Codable, Hashable, Sendable {
        /// The child's plan (`KidsPlan.lockToLobby`).
        case viewer
        /// A grown-up chose for this device.
        case device
    }

    public var wanted: Bool
    public var source: Source

    public init(wanted: Bool, source: Source = .viewer) {
        self.wanted = wanted
        self.source = source
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        wanted = try c.decode(Bool.self, forKey: .wanted)
        source = (try? c.decodeIfPresent(Source.self, forKey: .source)) ?? .viewer
    }
}

/// What a device says of its lock to Lobby.
public enum KidsLockStatus: OpenStringEnum {
    /// Screen Time lets Lobby lock this device.
    case ready
    /// Nobody allowed it on this device yet, or it was taken back.
    case notSetUp
    /// Not an iPhone or iPad: nothing to lock.
    case unsupported
    case unknown(String)

    public static let knownCases: [KidsLockStatus] = [.ready, .notSetUp, .unsupported]

    public var rawValue: String {
        switch self {
        case .ready: "ready"
        case .notSetUp: "notSetUp"
        case .unsupported: "unsupported"
        case .unknown(let raw): raw
        }
    }
}

/// One of a child's devices, for the grown-ups' lock switches.
public struct KidsLockDevice: Codable, Hashable, Sendable, Identifiable {
    public var deviceId: String
    public var name: String
    public var platform: String
    /// What holds for it now.
    public var wanted: Bool
    public var source: KidsLockWish.Source
    /// What a grown-up chose for this device; nil: as the plan says.
    public var choice: Bool?
    /// What the device said last; nil: nothing yet.
    public var status: KidsLockStatus?
    /// It said it shields the other apps now.
    public var locked: Bool
    public var reportedAt: Int64?

    public var id: String { deviceId }

    public init(
        deviceId: String, name: String, platform: String = "ipados", wanted: Bool, source: KidsLockWish.Source = .viewer,
        choice: Bool? = nil, status: KidsLockStatus? = nil, locked: Bool = false, reportedAt: Int64? = nil
    ) {
        self.deviceId = deviceId
        self.name = name
        self.platform = platform
        self.wanted = wanted
        self.source = source
        self.choice = choice
        self.status = status
        self.locked = locked
        self.reportedAt = reportedAt
    }
}

/// `GET /v1/me/kids`.
public struct KidsMe: Codable, Hashable, Sendable {
    public var profileId: String
    public var now: KidsNow
    public var plan: KidsPlan
    public var timeZone: String
    public var request: KidsRequest?
    public var signed: SignedKidsPlan
    public var publicKey: String
    public var serverTime: Int64
    /// Who is asked, by name: "Asking Dad…". Empty from a server from before names.
    public var askNames: [String]
    public var musicLibraries: [KidsMusicLibrary]
    /// Whether this device locks itself to Lobby while the child is in front. Nil from a server
    /// from before the lock.
    public var lock: KidsLockWish?

    public init(
        profileId: String, now: KidsNow, plan: KidsPlan, timeZone: String, request: KidsRequest?, signed: SignedKidsPlan,
        publicKey: String, serverTime: Int64, askNames: [String] = [], musicLibraries: [KidsMusicLibrary] = [],
        lock: KidsLockWish? = nil
    ) {
        self.profileId = profileId
        self.now = now
        self.plan = plan
        self.timeZone = timeZone
        self.request = request
        self.signed = signed
        self.publicKey = publicKey
        self.serverTime = serverTime
        self.askNames = askNames
        self.musicLibraries = musicLibraries
        self.lock = lock
    }

    private enum CodingKeys: String, CodingKey {
        case profileId, now, plan, timeZone, request, signed, publicKey, serverTime, askNames, musicLibraries, lock
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profileId = try c.decode(String.self, forKey: .profileId)
        now = try c.decode(KidsNow.self, forKey: .now)
        plan = try c.decode(KidsPlan.self, forKey: .plan)
        timeZone = try c.decode(String.self, forKey: .timeZone)
        request = try c.decodeIfPresent(KidsRequest.self, forKey: .request)
        signed = try c.decode(SignedKidsPlan.self, forKey: .signed)
        publicKey = try c.decode(String.self, forKey: .publicKey)
        serverTime = try c.decode(Int64.self, forKey: .serverTime)
        askNames = try c.decodeIfPresent([String].self, forKey: .askNames) ?? []
        musicLibraries = try c.decodeIfPresent([KidsMusicLibrary].self, forKey: .musicLibraries) ?? []
        lock = try c.decodeIfPresent(KidsLockWish.self, forKey: .lock)
    }
}

/// `GET /v1/profiles/{id}/kids/plan` and the grown-ups' changes.
public struct KidsPlanView: Codable, Hashable, Sendable {
    public var profileId: String
    public var plan: KidsPlan
    /// False: nobody set a plan; `plan` is then as before plans.
    public var planned: Bool
    public var timeZone: String
    public var now: KidsNow
    public var grants: [KidsGrant]
    public var musicLibraries: [KidsMusicLibrary]
    public var grownUps: [KidsGrownUp]
    public var adminDevices: [KidsAdminDevice]
    /// The child's devices, for Lock to Lobby. Empty from a server from before the lock.
    public var lockDevices: [KidsLockDevice]

    public init(
        profileId: String, plan: KidsPlan, planned: Bool, timeZone: String, now: KidsNow, grants: [KidsGrant] = [],
        musicLibraries: [KidsMusicLibrary] = [], grownUps: [KidsGrownUp] = [], adminDevices: [KidsAdminDevice] = [],
        lockDevices: [KidsLockDevice] = []
    ) {
        self.profileId = profileId
        self.plan = plan
        self.planned = planned
        self.timeZone = timeZone
        self.now = now
        self.grants = grants
        self.musicLibraries = musicLibraries
        self.grownUps = grownUps
        self.adminDevices = adminDevices
        self.lockDevices = lockDevices
    }

    private enum CodingKeys: String, CodingKey {
        case profileId, plan, planned, timeZone, now, grants, musicLibraries, grownUps, adminDevices, lockDevices
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profileId = try c.decode(String.self, forKey: .profileId)
        plan = try c.decode(KidsPlan.self, forKey: .plan)
        planned = try c.decodeIfPresent(Bool.self, forKey: .planned) ?? false
        timeZone = try c.decode(String.self, forKey: .timeZone)
        now = try c.decode(KidsNow.self, forKey: .now)
        grants = try c.decodeIfPresent([KidsGrant].self, forKey: .grants) ?? []
        musicLibraries = try c.decodeIfPresent([KidsMusicLibrary].self, forKey: .musicLibraries) ?? []
        grownUps = try c.decodeIfPresent([KidsGrownUp].self, forKey: .grownUps) ?? []
        adminDevices = try c.decodeIfPresent([KidsAdminDevice].self, forKey: .adminDevices) ?? []
        lockDevices = try c.decodeIfPresent([KidsLockDevice].self, forKey: .lockDevices) ?? []
    }
}

/// What a place report says: never where the device is.
public enum KidsPlaceReport: Hashable, Sendable {
    case inside(placeID: String)
    case outside
    case unknown
}

/// How long an answer or override runs.
public enum KidsLength: Hashable, Sendable {
    case minutes(Int)
    case until(Date)
    /// Until the plan's next switch.
    case nextSwitch
}
