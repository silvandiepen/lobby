// SPDX-License-Identifier: MPL-2.0
#if os(iOS) || os(macOS)
import Foundation
import LobbyKit
import OSLog
import UserNotifications
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// A child's question, and a device that waits to be let in, on a grown-up's lock screen: the
/// server's push (docs/operations.md, Push), and a notice of this app's own for what the live
/// channel says while the app is in the background. Watch, Listen and No answer from there.
@MainActor
final class PushCenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushCenter()

    nonisolated static let kidsCategory = "LOBBY_KIDS_QUESTION"
    nonisolated static let watch = "LOBBY_KIDS_WATCH"
    nonisolated static let listen = "LOBBY_KIDS_LISTEN"
    nonisolated static let no = "LOBBY_KIDS_NO"
    nonisolated static let pairingCategory = "LOBBY_PAIRING_REQUEST"
    nonisolated static let outsidePairingCategory = "LOBBY_OUTSIDE_PAIRING_REQUEST"
    nonisolated static let acceptPairing = "LOBBY_PAIRING_ACCEPT"
    nonisolated static let declinePairing = "LOBBY_PAIRING_DECLINE"

    /// The device token Apple handed over, once it did.
    var token: Data?
    private weak var servers: ServersModel?
    private var started = false

    /// Sandbox or production, by what this build is signed with (`PushEnvironmentDetector`).
    nonisolated static let environment = PushEnvironmentDetector.current()
    private nonisolated static let log = Logger(subsystem: "mt.sil.lobby", category: "push")

    /// The answer an action of a notification stands for.
    nonisolated static func answer(for action: String) -> KidsAnswer? {
        switch action {
        case watch: .watch
        case listen: .listen
        case no: .no
        default: nil
        }
    }

    /// Watch, Listen and No under a child's question. Watch and Listen let the child in, so they
    /// ask for the device to be unlocked first: a locked phone in the child's hands must not
    /// answer yes. No only keeps things as they are, so it works from the lock screen.
    nonisolated static func kidsQuestionCategory() -> UNNotificationCategory {
        let actions = [
            UNNotificationAction(identifier: watch, title: "Watch", options: [.authenticationRequired]),
            UNNotificationAction(identifier: listen, title: "Listen", options: [.authenticationRequired]),
            UNNotificationAction(identifier: no, title: "No", options: [.destructive]),
        ]
        return UNNotificationCategory(identifier: kidsCategory, actions: actions, intentIdentifiers: [])
    }

    nonisolated static func pairingRequestCategory(outside: Bool = false) -> UNNotificationCategory {
        let accept: UNNotificationAction = if outside {
            UNTextInputNotificationAction(
                identifier: acceptPairing, title: "Accept", options: [.authenticationRequired],
                textInputButtonTitle: "Compare and Accept", textInputPlaceholder: "Six digits on the new device")
        } else {
            UNNotificationAction(identifier: acceptPairing, title: "Accept", options: [.authenticationRequired])
        }
        let decline = UNNotificationAction(identifier: declinePairing, title: "Decline", options: [.destructive])
        return UNNotificationCategory(
            identifier: outside ? outsidePairingCategory : pairingCategory,
            actions: [accept, decline], intentIdentifiers: [])
    }

    func start(servers: ServersModel) {
        self.servers = servers
        guard !started else { return }
        started = true
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            Self.kidsQuestionCategory(), Self.pairingRequestCategory(), Self.pairingRequestCategory(outside: true),
        ])
        Task {
            let allowed: Bool
            do {
                allowed = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            } catch {
                Self.log.error("Asking for notification permission failed: \(error.localizedDescription, privacy: .public)")
                allowed = false
            }
            guard allowed else {
                Self.log.notice("Notifications are off for Lobby: no push token is asked for")
                // Notifications are off for Lobby: the server forgets where it pushed to.
                await servers.active.environment.unregisterPush()
                return
            }
            #if os(iOS)
            UIApplication.shared.registerForRemoteNotifications()
            #else
            NSApplication.shared.registerForRemoteNotifications()
            #endif
        }
    }

    /// Apple gave this device a token: the server in use hears it.
    func registered(_ token: Data) {
        self.token = token
        Self.log.info("Apple gave this device a push token (\(Self.environment.rawValue, privacy: .public))")
        Task { await servers?.active.registerPushIfNeeded() }
    }

    /// Apple could not give this device a token: no push will arrive until it can.
    func failed(_ error: Error) {
        Self.log.error("Registering for remote notifications failed: \(error.localizedDescription, privacy: .public)")
    }

    /// A question the live channel brought while the app is behind another one.
    func notify(_ request: KidsRequest) {
        let content = UNMutableNotificationContent()
        let name = request.viewer?.name ?? "A child"
        content.title = request.title.map { "\(name) wants to watch \($0.title)" } ?? "\(name) wants to open Lobby"
        content.body = "Watch, Listen or No"
        content.categoryIdentifier = Self.kidsCategory
        content.threadIdentifier = "kids-\(request.profileId)"
        content.sound = .default
        content.userInfo = ["lobby": ["kind": "kidsRequest", "requestId": request.id]]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: request.id, content: content, trigger: nil))
    }

    /// A question that was answered, here or elsewhere, leaves the lock screen.
    func forget(_ requestID: String) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [requestID])
    }

    private func decidePairing(
        _ requestID: String, serverID: String, accepts: Bool, outside: Bool, comparison: String?
    ) async -> Bool {
        let problem: String
        do {
            guard let app = servers?.active, app.serverInfo?.id == serverID else {
                throw LobbyError.unreachable(.cannotConnectToHost)
            }
            try await app.asManager { client in
                if !outside {
                    try await client.decidePairing(requestID: requestID, accepts: accepts)
                } else if accepts {
                    guard let comparison else { throw LobbyError.invalidRequest(message: "Enter the six digits.") }
                    _ = try await client.approveOutside(id: requestID, comparison: comparison)
                } else {
                    try await client.refuseOutside(id: requestID)
                }
            }
            return true
        } catch let error as LobbyError where error.isUnreachable {
            problem = "Lobby could not reach the server for this request. Open Lobby to try again."
        } catch {
            problem = "The server could not act on this request. Open Lobby to check which devices are waiting."
        }
        let content = UNMutableNotificationContent()
        content.title = "Pairing request could not be answered"
        content.body = problem
        let notification = UNNotificationRequest(identifier: "pairing-problem-\(requestID)", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(notification)
        return false
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo["lobby"] as? [String: Any]
        guard let requestID = info?["requestId"] as? String else { return }
        let serverID = info?["serverId"] as? String
        let action = response.actionIdentifier
        if info?["kind"] as? String == "pairing",
           let serverID,
           action == Self.acceptPairing || action == Self.declinePairing {
            let outside = info?["outside"] as? Bool == true
            let comparison = (response as? UNTextInputNotificationResponse)?.userText.trimmingCharacters(in: .whitespacesAndNewlines)
            if await decidePairing(
                requestID, serverID: serverID, accepts: action == Self.acceptPairing,
                outside: outside, comparison: comparison
            ) {
                center.removeDeliveredNotifications(withIdentifiers: [response.notification.request.identifier])
            }
            return
        }
        guard let answer = Self.answer(for: action) else { return }
        await MainActor.run { [weak self] in
            guard let app = self?.servers?.active else { return }
            // Only the server the question came from can take its answer.
            if let serverID, let known = app.serverInfo?.id, known != serverID { return }
            Task { await app.answerKids(requestID, answer) }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // In front, the app shows the question itself; also one that came sealed through the
        // relay and that the notification service could not open.
        let content = notification.request.content
        let unopened = (content.userInfo["lobby"] as? [String: Any])?["s"] != nil
        return content.categoryIdentifier == Self.kidsCategory || unopened ? [] : [.banner, .sound]
    }
}
#endif
