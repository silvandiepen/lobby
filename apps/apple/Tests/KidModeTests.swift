// SPDX-License-Identifier: MPL-2.0
import Foundation
import LobbyKit
import Testing

@testable import Lobby

/// The quick sheet for a kid's mode, and what Siri resolves to.
@MainActor
@Suite struct KidModeTests {
    private static func now(_ mode: KidsMode, reason: KidsReason = .schedule, waiting: Bool = false, until: Int64? = nil) -> KidsNow {
        KidsNow(
            at: KidsModeAt(mode: mode, reason: reason, browse: mode == .everything, video: mode == .everything ? .all : .none, listening: mode != .nothing, waiting: waiting),
            until: until)
    }

    private static func view(_ now: KidsNow, plan: KidsPlan = .none) -> KidsPlanView {
        KidsPlanView(profileId: "tig", plan: plan, planned: true, timeZone: "Europe/Amsterdam", now: now)
    }

    /// A port that records what the model asks and answers like the server.
    @MainActor private final class Server {
        var overrides: [(KidsMode, KidsLength?)] = []
        var ended = 0
        var countdowns: [(Int, KidsLength?)] = []
        var cancelled = 0
        var finished = 0
        var plans: [KidsPlan] = []
        var plan = KidsPlan.none

        var port: KidModePort {
            KidModePort(
                plan: { KidModeTests.view(KidModeTests.now(.everything), plan: self.plan) },
                override: { mode, length in
                    self.overrides.append((mode, length))
                    return KidModeTests.view(KidModeTests.now(mode, reason: .override))
                },
                endOverride: {
                    self.ended += 1
                    return KidModeTests.view(KidModeTests.now(.everything))
                },
                setPlan: { plan in
                    self.plans.append(plan)
                    self.plan = plan
                    return KidModeTests.view(KidModeTests.now(.everything), plan: plan)
                },
                countdown: { seconds, length in
                    self.countdowns.append((seconds, length))
                    var now = KidModeTests.now(.everything)
                    now.countdown = KidsOffCountdown(endsAt: 1_800_000_000_000 + Int64(seconds) * 1000, until: 1_800_003_600_000, setAt: 1_800_000_000_000)
                    return KidModeTests.view(now)
                },
                cancelCountdown: {
                    self.cancelled += 1
                    return KidModeTests.view(KidModeTests.now(.everything))
                },
                finishCountdown: {
                    self.finished += 1
                    return KidModeTests.view(KidModeTests.now(.nothing, reason: .override))
                })
        }
    }

    private func model(_ server: Server, allowed: Bool = true, now: KidsNow? = nil, clock: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> KidModeModel {
        KidModeModel(profileID: "tig", name: "Tig", now: now, isAllowed: allowed, port: server.port, clock: { clock })
    }

    // MARK: Length

    @Test func theDefaultLengthIsUntilTheNextSwitch() async {
        let server = Server()
        let model = model(server)
        #expect(model.length == .nextSwitch)
        await model.set(.listening)
        #expect(server.overrides.count == 1)
        #expect(server.overrides[0].0 == .listening)
        #expect(server.overrides[0].1 == .nextSwitch)
    }

    @Test func aChosenLengthIsSentAsChosen() async {
        let server = Server()
        let model = model(server)
        for (choice, expected) in [(KidModeLength.halfHour, KidsLength.minutes(30)), (.hour, .minutes(60)), (.twoHours, .minutes(120))] {
            model.length = choice
            await model.set(.nothing)
            #expect(server.overrides.last?.1 == expected)
        }
    }

    // MARK: Turn off with countdown

    @Test func turnsOffAfterTheChosenMinutesForTheChosenLength() async {
        let server = Server()
        let model = model(server)
        #expect(model.countdownMinutes == 5 && KidsTurnOffText.minuteChoices == [1, 2, 5, 10, 15])
        await model.turnOff(inMinutes: 5)
        #expect(server.countdowns.count == 1)
        #expect(server.countdowns[0].0 == 300)
        #expect(server.countdowns[0].1 == .nextSwitch)
        #expect(model.countdown?.endsAt == 1_800_000_300_000)
        #expect(KidModeText.status(model.now).contains("turning off at"))
        model.length = .hour
        await model.turnOff(inMinutes: 2)
        #expect(server.countdowns.last?.0 == 120 && server.countdowns.last?.1 == .minutes(60))
    }

    @Test func aCountdownAcrossMidnightUsesTheDueDaysMidnight() async {
        let server = Server()
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 23, minute: 50))!
        let model = KidModeModel(
            profileID: "tig", name: "Tig", now: Self.now(.everything, until: nil), isAllowed: true,
            port: server.port, clock: { now })
        await model.turnOff(inMinutes: 15)
        let due = now.addingTimeInterval(15 * 60)
        #expect(server.countdowns.last?.1 == .until(KidModeModel.endOfDay(due)))
        #expect(model.problem == nil)
    }

    @Test func cancelsAndTurnsOffNow() async {
        let server = Server()
        let model = model(server)
        await model.turnOff(inMinutes: 1)
        await model.cancelCountdown()
        #expect(server.cancelled == 1 && model.countdown == nil)
        await model.turnOffNow()
        #expect(server.finished == 1 && model.now?.at.mode == .nothing)
    }

    @Test func onlyAnAdminTurnsOffWithACountdown() async {
        let server = Server()
        let model = model(server, allowed: false)
        await model.turnOff(inMinutes: 5)
        #expect(server.countdowns.isEmpty && model.problem != nil)
    }

    @Test func saysHowLongIsLeftInAChildsWords() {
        #expect(KidsTurnOffText.clock(272) == "4:32")
        #expect(KidsTurnOffText.clock(0.2) == "0:01")
        #expect(KidsTurnOffText.clock(-3) == "0:00")
        #expect(KidsTurnOffText.line(left: 272) == "Lobby rests in 4:32")
        #expect(KidsTurnOffText.parent(left: 272) == "Turning off in 4:32")
        #expect(KidsTurnOffText.hint(left: 45).contains("Almost time"))
        #expect(!KidsTurnOffText.hint(left: 120).contains("Almost time"))
    }

    @Test func countsDownByTheServersClockNotTheDevices() {
        let timer = KidsTurnOffTimer()
        // The server says it is T; the device's own clock is irrelevant from then on.
        timer.note(serverTime: 1_000_000)
        let countdown = KidsOffCountdown(endsAt: 1_300_000, until: 1_900_000, setAt: 1_000_000)
        let left = timer.left(countdown)
        #expect(left > 299 && left <= 300)
        #expect(timer.fraction(countdown) > 0.99)
    }

    @Test func aTimeThatHasPassedMeansThatTimeTomorrow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let noon = calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 12))!
        let earlier = noon.addingTimeInterval(-3 * 3600)
        let later = noon.addingTimeInterval(2 * 3600)
        let tomorrow = KidModeModel.next(time: earlier, after: noon, calendar: calendar)
        #expect(tomorrow > noon && tomorrow.timeIntervalSince(noon) == 21 * 3600)
        #expect(KidModeModel.next(time: later, after: noon, calendar: calendar).timeIntervalSince(noon) == 2 * 3600)
    }

    @Test func aTwentyFiveHourDayUsesTheLongestSupportedDuration() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let early = calendar.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 0, minute: 15))!
        let midnight = KidModeModel.endOfDay(early, calendar: calendar)
        #expect(midnight.timeIntervalSince(early) == (24 * 60 + 45) * 60)
        #expect(KidModeModel.boundedLength(ending: midnight, after: early) == .minutes(1_440))
    }

    @Test func untilATimeSendsADate() async {
        let server = Server()
        let model = model(server)
        model.length = .untilTime
        await model.set(.everything)
        guard case .until(let date)? = server.overrides.last?.1 else {
            Issue.record("Expected a time, got \(String(describing: server.overrides.last?.1))")
            return
        }
        #expect(date > Date(timeIntervalSince1970: 1_800_000_000))
    }

    // MARK: No next switch

    @Test func withoutANextSwitchTheDefaultIsTonight() async {
        let server = Server()
        // A plan that never switches: the glance has no end, and no override runs.
        let model = model(server, now: Self.now(.everything, until: nil))
        #expect(!model.hasNextSwitch)
        #expect(model.length == .tonight)
        #expect(!model.lengthChoices.contains(.nextSwitch))
        await model.set(.listening)
        #expect(model.problem == nil)
        guard case .until(let end)? = server.overrides.last?.1 else {
            Issue.record("Expected until tonight, got \(String(describing: server.overrides.last?.1))")
            return
        }
        #expect(end > Date(timeIntervalSince1970: 1_800_000_000) && end.timeIntervalSince1970 - 1_800_000_000 <= 86_400)
    }

    @Test func aSwitchBeyondTheServerLimitUsesTonight() {
        let model = model(Server(), now: Self.now(.everything, until: 1_800_086_400_001))
        #expect(!model.hasNextSwitch)
        #expect(model.length == .tonight)
    }

    @Test func aNextSwitchKeepsTheDefault() {
        let model = model(Server(), now: Self.now(.everything, until: 1_800_003_600_000))
        #expect(model.hasNextSwitch && model.length == .nextSwitch)
        #expect(model.lengthChoices.contains(.nextSwitch) && model.lengthChoices.contains(.tonight))
    }

    @Test func aRefusedNextSwitchFallsBackToTonightWithoutAnError() async {
        // Under an override the glance cannot tell; the server answers 409 no_switch.
        let calls = Calls()
        let port = KidModePort(
            plan: { Self.view(Self.now(.everything)) },
            override: { mode, length in
                calls.lengths.append(length)
                if length == .nextSwitch { throw LobbyError.conflict(message: "The plan does not switch within a week.", progress: nil) }
                return Self.view(Self.now(mode, reason: .override))
            },
            endOverride: { Self.view(Self.now(.everything)) },
            setPlan: { Self.view(Self.now(.everything), plan: $0) })
        let model = KidModeModel(
            profileID: "tig", name: "Tig", now: Self.now(.nothing, reason: .override, until: 1_800_003_600_000), isAllowed: true, port: port,
            clock: { Date(timeIntervalSince1970: 1_800_000_000) })
        #expect(model.length == .nextSwitch)
        await model.set(.everything)
        #expect(model.problem == nil)
        #expect(calls.lengths.count == 2)
        guard case .until? = calls.lengths.last ?? nil else {
            Issue.record("Expected a time, got \(String(describing: calls.lengths.last))")
            return
        }
        #expect(!model.hasNextSwitch && model.length == .tonight)
    }

    @MainActor private final class Calls { var lengths: [KidsLength?] = [] }

    // MARK: Back to the schedule

    @Test func backToTheScheduleEndsTheOverrideOnly() async {
        let server = Server()
        let model = model(server, now: Self.now(.nothing, reason: .override))
        #expect(model.hasOverride)
        await model.backToSchedule()
        #expect(server.ended == 1)
        #expect(server.overrides.isEmpty)
        #expect(!model.hasOverride)
        #expect(model.status == "Everything")
    }

    @Test func settingAModeMakesItAnOverride() async {
        let server = Server()
        let model = model(server, now: Self.now(.everything))
        #expect(!model.hasOverride)
        await model.set(.nothing)
        #expect(model.hasOverride)
        #expect(model.now?.at.mode == .nothing)
        #expect(model.problem == nil)
    }

    // MARK: Permission

    @Test func onlyAGrownUpWhoManagesMaySet() {
        #expect(KidModeAccess.allows(isManager: true, isKidsMode: false))
        #expect(!KidModeAccess.allows(isManager: false, isKidsMode: false))
        #expect(!KidModeAccess.allows(isManager: true, isKidsMode: true))
    }

    @Test func aModelWithoutPermissionSendsNothing() async {
        let server = Server()
        let model = model(server, allowed: false)
        #expect(!model.canSet)
        await model.set(.everything)
        await model.backToSchedule()
        await model.setMusic(false)
        #expect(server.overrides.isEmpty && server.ended == 0 && server.plans.isEmpty)
        #expect(model.problem != nil)
    }

    @Test func aFailureIsShownAndKeepsWhatHeld() async {
        let port = KidModePort(
            plan: { throw LobbyError.unreachable(.notConnectedToInternet) },
            override: { _, _ in throw LobbyError.unreachable(.notConnectedToInternet) },
            endOverride: { throw LobbyError.unreachable(.notConnectedToInternet) },
            setPlan: { _ in throw LobbyError.unreachable(.notConnectedToInternet) })
        let model = KidModeModel(profileID: "tig", name: "Tig", now: Self.now(.everything), isAllowed: true, port: port)
        await model.set(.nothing)
        #expect(model.problem != nil)
        #expect(model.now?.at.mode == .everything)
        #expect(model.lastSet == nil)
    }

    // MARK: Basics

    @Test func theBasicsChangeThePlanAndNothingElse() async {
        let server = Server()
        server.plan = KidsPlan(defaultMode: .everything, music: true, lockToLobby: false)
        let model = model(server)
        await model.loadPlan()
        await model.setMusic(false)
        await model.setLock(true)
        #expect(server.plans.count == 2)
        #expect(server.plans.last?.music == false)
        #expect(server.plans.last?.lockToLobby == true)
        #expect(server.plans.last?.defaultMode == .everything)
    }

    // MARK: Words

    @Test func saysTheModeInWords() {
        let end = Int64(Date(timeIntervalSince1970: 1_800_000_000).timeIntervalSince1970 * 1000)
        let time = Date(millisecondsSince1970: end).formatted(date: .omitted, time: .shortened)
        #expect(KidModeText.status(Self.now(.listening, until: end)) == "Only listening · until \(time)")
        let midnight = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime)!
        #expect(KidModeText.status(Self.now(.nothing, until: Int64(midnight.timeIntervalSince1970 * 1000))) == "Resting · until midnight")
        #expect(KidModeText.status(Self.now(.nothing)) == "Resting")
        #expect(KidModeText.status(Self.now(.everything)) == "Everything")
        #expect(KidModeText.status(Self.now(.ask, waiting: true)) == "Asking…")
        #expect(KidModeText.status(Self.now(.ask)) == "Ask first")
    }

    // MARK: Siri

    private static let profiles = [
        Profile(id: "tig-id", name: "Tig", color: "green", kids: KidsSettings()),
        Profile(id: "yeva-id", name: "Yeva", color: "pink", kids: KidsSettings()),
        Profile(id: "sil-id", name: "Sil", color: "blue"),
    ]

    @Test func siriOffersOnlyKidsToAnAdmin() {
        #expect(KidModeAccess.kids(in: Self.profiles, isManager: true, isKidsMode: false).map(\.name) == ["Tig", "Yeva"])
        #expect(KidModeAccess.kids(in: Self.profiles, isManager: false, isKidsMode: false).isEmpty)
        #expect(KidModeAccess.kids(in: Self.profiles, isManager: true, isKidsMode: true).isEmpty)
    }

    @Test func siriFindsAKidByIDOrName() throws {
        let byID = try KidModeIntentResolver.resolve("yeva-id", in: Self.profiles, isManager: true, isKidsMode: false)
        #expect(byID.name == "Yeva")
        let byName = try KidModeIntentResolver.resolve("tig", in: Self.profiles, isManager: true, isKidsMode: false)
        #expect(byName.id == "tig-id")
    }

    @Test func siriRefusesWhatItShouldNot() {
        #expect(throws: KidModeIntentError.noSuchKid) {
            try KidModeIntentResolver.resolve("Sil", in: Self.profiles, isManager: true, isKidsMode: false)
        }
        #expect(throws: KidModeIntentError.noSuchKid) {
            try KidModeIntentResolver.resolve("Nobody", in: Self.profiles, isManager: true, isKidsMode: false)
        }
        #expect(throws: KidModeIntentError.notAnAdmin) {
            try KidModeIntentResolver.resolve("Tig", in: Self.profiles, isManager: false, isKidsMode: false)
        }
    }

    @Test func theIntentsChoicesAreTheKidsModes() {
        #expect(KidModeChoice.onlyListening.mode == .listening)
        #expect(KidModeChoice.askFirst.mode == .ask)
        #expect(KidModeLengthChoice.oneHour.length == .hour)
        #expect(KidModeLengthChoice.untilNextSwitch.length == .nextSwitch)
    }
}
