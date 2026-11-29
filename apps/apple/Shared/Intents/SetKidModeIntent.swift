// SPDX-License-Identifier: MPL-2.0
import AppIntents
import LobbyKit

/// A mode for the intent: the four of a kids plan, in the words of the app.
enum KidModeChoice: String, AppEnum {
    case everything, askFirst, onlyListening, nothing

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mode"
    static let caseDisplayRepresentations: [KidModeChoice: DisplayRepresentation] = [
        .everything: "Everything",
        .askFirst: "Ask first",
        .onlyListening: "Only listening",
        .nothing: "Nothing",
    ]

    var mode: KidsMode {
        switch self {
        case .everything: .everything
        case .askFirst: .ask
        case .onlyListening: .listening
        case .nothing: .nothing
        }
    }
}

/// How long it holds; left out, until the next switch.
enum KidModeLengthChoice: String, AppEnum {
    case thirtyMinutes, oneHour, twoHours, untilNextSwitch

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Length"
    static let caseDisplayRepresentations: [KidModeLengthChoice: DisplayRepresentation] = [
        .thirtyMinutes: "30 minutes",
        .oneHour: "1 hour",
        .twoHours: "2 hours",
        .untilNextSwitch: "Until the next switch",
    ]

    var length: KidModeLength {
        switch self {
        case .thirtyMinutes: .halfHour
        case .oneHour: .hour
        case .twoHours: .twoHours
        case .untilNextSwitch: .nextSwitch
        }
    }
}

/// How long until Lobby turns off, for "Turn off Tig in 5 minutes"; Siri fills phrases with choices.
enum KidCountdownChoice: Int, AppEnum {
    case oneMinute = 1, twoMinutes = 2, fiveMinutes = 5, tenMinutes = 10, fifteenMinutes = 15

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Countdown"
    static let caseDisplayRepresentations: [KidCountdownChoice: DisplayRepresentation] = [
        .oneMinute: "1 minute",
        .twoMinutes: "2 minutes",
        .fiveMinutes: "5 minutes",
        .tenMinutes: "10 minutes",
        .fifteenMinutes: "15 minutes",
    ]
}

/// A kid of the active server's household. Only a grown-up who manages it is offered any.
struct KidEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Kid"
    static let defaultQuery = KidEntityQuery()

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct KidEntityQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [KidEntity] {
        await KidModeIntentBridge.kids().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [KidEntity] {
        await KidModeIntentBridge.kids().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [KidEntity] {
        await KidModeIntentBridge.kids()
    }
}

/// Reaches the model of the server in use, from where the system runs an intent.
@MainActor
enum KidModeIntentBridge {
    /// The model of the active server, started and with its viewers, or nil when there is none.
    static func app() async -> AppModel? {
        guard case .success(let servers) = AppLaunch.shared.result else { return nil }
        let app = servers.active
        await app.start()
        if app.profiles.isEmpty { await app.fetchProfiles() }
        return app
    }

    static func kids() async -> [KidEntity] {
        guard let app = await app() else { return [] }
        return app.kidsToSet.map { KidEntity(id: $0.id, name: $0.name) }
    }

    /// The names of the kids may have changed: Siri learns them again.
    static func refreshShortcuts() { LobbyShortcuts.updateAppShortcutParameters() }
}

/// "Set Tig to only listening": a kid's mode, from Siri, Shortcuts or Spotlight.
struct SetKidModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Kid Mode"
    static let description = IntentDescription(
        "Sets what a child can do in Lobby: everything, ask first, only listening or nothing.",
        categoryName: "Kids")
    static let openAppWhenRun = false

    @Parameter(title: "Kid") var kid: KidEntity
    @Parameter(title: "Mode") var mode: KidModeChoice
    @Parameter(title: "Length", description: "Left out: until the next switch of the schedule.") var length: KidModeLengthChoice?

    static var parameterSummary: some ParameterSummary {
        Summary("Set \(\.$kid) to \(\.$mode)") {
            \.$length
        }
    }

    init() {}

    init(mode: KidModeChoice) { self.mode = mode }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let app = await KidModeIntentBridge.app() else { throw KidModeIntentFailure.notReady }
        let profile: Profile
        do {
            profile = try KidModeIntentResolver.resolve(kid.id, in: app.profiles, isManager: app.isManager, isKidsMode: app.isKidsMode)
        } catch KidModeIntentError.notAnAdmin {
            throw KidModeIntentFailure.notAnAdmin
        } catch {
            throw KidModeIntentFailure.noSuchKid(kid.name)
        }
        let model = app.kidModeModel(for: profile)
        model.length = (length ?? .untilNextSwitch).length
        await model.set(mode.mode)
        if let problem = model.problem { throw KidModeIntentFailure.failed(problem) }
        return .result(dialog: "\(profile.name): \(KidModeText.status(model.now)).")
    }
}

/// "Turn off Tig in 5 minutes": Lobby goes to Nothing for a kid after a countdown that the kid sees.
struct TurnOffKidIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn Off Kid with Countdown"
    static let description = IntentDescription(
        "Turns Lobby off for a child after a countdown that their screen shows, and keeps it off until the next switch.",
        categoryName: "Kids")
    static let openAppWhenRun = false

    @Parameter(title: "Kid") var kid: KidEntity
    @Parameter(title: "Countdown", default: .fiveMinutes, requestValueDialog: "In how long?") var countdown: KidCountdownChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Turn off \(\.$kid) in \(\.$countdown)")
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let app = await KidModeIntentBridge.app() else { throw KidModeIntentFailure.notReady }
        let profile: Profile
        do {
            profile = try KidModeIntentResolver.resolve(kid.id, in: app.profiles, isManager: app.isManager, isKidsMode: app.isKidsMode)
        } catch KidModeIntentError.notAnAdmin {
            throw KidModeIntentFailure.notAnAdmin
        } catch {
            throw KidModeIntentFailure.noSuchKid(kid.name)
        }
        let model = app.kidModeModel(for: profile)
        model.length = .nextSwitch
        await model.turnOff(inMinutes: countdown.rawValue)
        if let problem = model.problem { throw KidModeIntentFailure.failed(problem) }
        return .result(dialog: "\(profile.name): Lobby turns off in \(countdown.rawValue) \(countdown.rawValue == 1 ? "minute" : "minutes").")
    }
}

enum KidModeIntentFailure: Error, CustomLocalizedStringResourceConvertible {
    case notReady, notAnAdmin, noSuchKid(String), failed(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notReady: "Lobby is not ready. Open it once and try again."
        case .notAnAdmin: "Only a grown-up who manages this household can set a kid's mode here."
        case .noSuchKid(let name): "There is no kid called \(name) on this server."
        case .failed(let problem): "\(problem)"
        }
    }
}

/// The phrases: one per mode, as a kid's name is the one thing Siri can fill in a phrase.
struct LobbyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SetKidModeIntent(mode: .everything),
            phrases: ["Set \(\.$kid) to everything in \(.applicationName)", "Give \(\.$kid) everything in \(.applicationName)"],
            shortTitle: "Everything", systemImageName: "play.tv")
        AppShortcut(
            intent: SetKidModeIntent(mode: .askFirst),
            phrases: ["Set \(\.$kid) to ask first in \(.applicationName)"],
            shortTitle: "Ask First", systemImageName: "hand.raised")
        AppShortcut(
            intent: SetKidModeIntent(mode: .onlyListening),
            phrases: ["Set \(\.$kid) to only listening in \(.applicationName)", "Only listening for \(\.$kid) in \(.applicationName)"],
            shortTitle: "Only Listening", systemImageName: "headphones")
        AppShortcut(
            intent: SetKidModeIntent(mode: .nothing),
            phrases: ["Set \(\.$kid) to nothing in \(.applicationName)", "Pause \(\.$kid) in \(.applicationName)"],
            shortTitle: "Nothing", systemImageName: "moon.zzz")
        AppShortcut(
            intent: TurnOffKidIntent(),
            // A phrase holds one parameter: Siri asks "In how long?" when it is not said in Shortcuts.
            phrases: ["Turn off \(\.$kid) with a countdown in \(.applicationName)", "Turn off \(\.$kid) soon in \(.applicationName)"],
            shortTitle: "Turn Off with Countdown", systemImageName: "timer")
    }
}
