// SPDX-License-Identifier: MPL-2.0
import XCTest

final class ManagerMacUITests: MacUITestCase {
    /// The Mac sets up a new server, becomes its manager, lets a waiting iPhone in with one click,
    /// removes it again, and keeps the list of viewers.
    func testAManagerClaimsApprovesADeviceAndKeepsTheViewers() async throws {
        let servers = try TestServers.load()
        launch()

        waitFor(app.buttons["connect.enterAddress"], "Enter Address").click()
        type(servers.fresh.url.absoluteString, into: waitFor(app.textFields["connect.address"], "The address field"))
        app.buttons["connect.continue"].click()
        waitFor(app.buttons["connect.setUp"], "Set Up This Server, on a new server").click()
        try skipWithoutAKeychain(unless: "profile.none")

        // The first viewer.
        app.buttons["profile.add"].click()
        type("Tester", into: waitFor(app.textFields["profile.name"], "The name field"))
        app.buttons["profile.save"].click()
        waitFor(app.buttons["profile.Tester"], "The new viewer").click()

        // The manager's page is in the sidebar, and has a key.
        waitFor(element("sidebar.Devices and Viewers"), "The manager's page in the sidebar")
        app.typeKey("5", modifierFlags: .command)
        waitFor(app.textFields["manage.code"], "The code field")
        waitFor(element("manage.server"), "The server's status")

        // An iPhone asks to join and shows a code.
        let asked = try await requestPairing(at: servers.fresh.url, deviceName: "Test iPhone")
        app.typeKey("r", modifierFlags: .command)
        waitFor(element("manage.waiting.Test iPhone"), "The device that is waiting")
        // One click on the waiting device approves it: no code to type.
        waitFor(app.buttons["manage.approveWaiting.Test iPhone"], "Approve, on the waiting device").click()
        waitForGone(element("manage.waiting.Test iPhone"), "The device that was waiting")
        // The iPhone collects its credential, and is a device from then on.
        try await asked.collect()
        app.typeKey("r", modifierFlags: .command)
        waitFor(element("manage.device.Test iPhone"), "The approved device in the list")
        try save("mac-manage-device-approved")

        // Remove it again.
        element("manage.device.Test iPhone").click()
        waitFor(app.buttons["device.remove"].firstMatch, "Remove Device, on its page").click()
        waitFor(app.buttons["manage.confirmRemoveDevice"].firstMatch, "The confirmation").click()
        waitForGone(element("manage.device.Test iPhone"), "The removed device")

        // A second viewer, added and removed.
        app.buttons["manage.addViewer"].click()
        type("Kid", into: waitFor(app.textFields["profile.name"], "The name field"))
        app.buttons["profile.save"].click()
        waitFor(element("manage.viewer.Kid"), "The new viewer in the list")
        app.buttons["manage.removeViewer.Kid"].click()
        waitFor(app.buttons["manage.confirmRemoveViewer"].firstMatch, "The confirmation").click()
        waitForGone(element("manage.viewer.Kid"), "The removed viewer")
    }

    func testTheNewViewerSheetAndManagerSidebar() async throws {
        let server = try TestServers.load().paired
        launch(namespace: "mac-ui-tests-manager-layout")

        waitFor(app.buttons["connect.enterAddress"], "Enter Address").click()
        type(server.url.absoluteString, into: waitFor(app.textFields["connect.address"], "The address field"))
        app.buttons["connect.continue"].click()
        waitFor(app.buttons["connect.pair"], "Pair This Device").click()
        try skipWithoutAKeychain(unless: "connect.code")
        let shown = waitFor(element("connect.code"), "The pairing code")
        let digits = ((shown.value as? String ?? "") + shown.label).filter(\.isNumber).prefix(6)
        try await ManagerAPI(server: server).approve(code: String(digits), role: "manager")

        // The viewer sheet has usable margins and keyboard actions.
        let addViewer = waitFor(app.buttons["profile.add"], "Add a viewer")
        addViewer.click()
        let name = waitFor(app.textFields["profile.name"], "The name field")
        let add = waitFor(app.buttons["profile.save"], "Add")
        XCTAssertFalse(add.isEnabled)
        let sheet = app.sheets.firstMatch
        XCTAssertGreaterThan(name.frame.minX - sheet.frame.minX, 20)
        XCTAssertGreaterThan(sheet.frame.maxX - name.frame.maxX, 20)
        let viewerAttachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        viewerAttachment.name = "mac-new-viewer"
        viewerAttachment.lifetime = .keepAlways
        self.add(viewerAttachment)
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        waitForGone(name, "The cancelled viewer sheet")
        addViewer.click()
        type("Layout Tester", into: waitFor(name, "The name field"))
        XCTAssertTrue(add.isEnabled)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        waitFor(app.buttons["profile.Layout Tester"], "The new viewer").click()

        // The manager's page is visible at the default sidebar width.
        let devices = waitFor(element("sidebar.Devices and Viewers"), "The manager's page in the sidebar")
        XCTAssertTrue(devices.isHittable)
        let sidebarAttachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        sidebarAttachment.name = "mac-sidebar-devices"
        sidebarAttachment.lifetime = .keepAlways
        self.add(sidebarAttachment)

        let splitter = waitFor(app.splitters.firstMatch, "The sidebar divider")
        let startingWidth = splitter.frame.midX - app.windows.firstMatch.frame.minX
        let divider = splitter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        divider.press(forDuration: 0.2, thenDragTo: divider.withOffset(CGVector(dx: 64, dy: 0)))
        let resizedWidth = splitter.frame.midX - app.windows.firstMatch.frame.minX
        XCTAssertGreaterThan(resizedWidth, startingWidth + 30)
        app.terminate()
        launch(namespace: "mac-ui-tests-manager-layout", clean: false)
        waitFor(element("sidebar.Devices and Viewers"), "The manager's sidebar after relaunch")
        waitFor(splitter, "The restored sidebar divider")
        let restoredWidth = splitter.frame.midX - app.windows.firstMatch.frame.minX
        XCTAssertEqual(restoredWidth, resizedWidth, accuracy: 5)
    }

    /// A Mac paired as a viewer browses and plays, and has none of the manager's tools.
    func testAViewerMacBrowsesPlaysAndHasNoManagerTools() async throws {
        let servers = try TestServers.load()
        launch()

        waitFor(app.buttons["connect.enterAddress"], "Enter Address").click()
        type(servers.paired.url.absoluteString, into: waitFor(app.textFields["connect.address"], "The address field"))
        app.buttons["connect.continue"].click()
        waitFor(app.buttons["connect.pair"], "Pair This Device").click()
        try skipWithoutAKeychain(unless: "connect.code")
        let shown = waitFor(element("connect.code"), "The pairing code")
        let digits = ((shown.value as? String ?? "") + shown.label).filter(\.isNumber).prefix(6)
        try await ManagerAPI(server: servers.paired).approve(code: String(digits), role: "viewer")
        waitFor(app.buttons["profile.Guest"], "The viewer picker").click()

        waitFor(element("sidebar.Movies"), "The sidebar")
        XCTAssertFalse(element("sidebar.Devices and Viewers").exists, "A viewer device has no manager page.")
        XCTAssertFalse(app.menuItems["Devices and Viewers"].exists, "Nor a menu item for it.")
        try save("mac-library-viewer")

        // Keys reach every section.
        app.typeKey("2", modifierFlags: .command)
        waitFor(app.buttons["Short Notice, 2021"].firstMatch, "The Movies grid").click()
        waitFor(app.buttons["detail.play"], "Play").click()
        waitFor(element("player.title"), "The player")
        // Twelve seconds of film: it plays to its end and the player closes itself.
        waitForGone(element("player.title"), "The player after the film ended", timeout: 60)
        waitFor(app.buttons["detail.play"], "The film's page")
    }
}
