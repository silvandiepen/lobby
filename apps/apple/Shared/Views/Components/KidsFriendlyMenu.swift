// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// Shows the household label in the title's More menu and confirms changes there.
struct KidsFriendlyMenu<Actions: View, MenuLabel: View>: View {
    enum Target: Sendable {
        case video(String)
        case music(LobbyClient.MusicCollection, String)
    }

    let target: Target
    let marked: Bool?
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var label: () -> MenuLabel

    @Environment(AppModel.self) private var app
    @State private var confirming = false
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        Menu {
            actions()
            if let marked, app.isOwnerManager, !app.isKidsMode {
                Button(
                    marked ? "Remove Kids-friendly Label…" : "Mark as Kids Friendly…",
                    systemImage: marked ? "person.2" : "person.2.fill"
                ) { confirming = true }
                .disabled(saving)
            }
        } label: {
            label()
        }
        .confirmationDialog(
            marked == true ? "Remove Kids-friendly Label?" : "Mark as Kids Friendly?",
            isPresented: $confirming,
            titleVisibility: .visible
        ) {
            if let marked {
                Button(marked ? "Remove Label" : "Mark as Kids Friendly") {
                    Task { await save(!marked) }
                }
            }
        } message: {
            Text(marked == true
                ? "Kids who have access through a folder or their own settings can still find this title."
                : "This can appear in Kids. Each child’s viewing and listening rules still apply.")
        }
        .alert("Couldn’t Update Kids-friendly Label", isPresented: Binding(
            get: { problem != nil }, set: { if !$0 { problem = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func save(_ marked: Bool) async {
        saving = true
        defer { saving = false }
        let target = target
        do {
            try await app.asManager { client in
                switch target {
                case let .video(id):
                    let current = try await client.itemEdit(id: id)
                    _ = try await client.updateItem(
                        id: id, changes: ItemChanges(kidsFriendly: marked), revision: current.revision)
                case let .music(collection, id):
                    try await client.setMusicKidsFriendly(marked, collection: collection, id: id)
                }
            }
            await app.refresh()
        } catch {
            problem = await app.managerProblem(error)
        }
    }
}
