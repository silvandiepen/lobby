// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// The quick sheet for one child: what holds now, four big modes, how long, and back to the
/// schedule. A tap on a mode applies it at once, for the chosen length.
struct KidModeSheet: View {
    let profile: Profile
    /// Music and Lock to Lobby, and a way to the child's full page: from the viewer switcher.
    var showsBasics = false
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var model: KidModeModel?

    var body: some View {
        NavigationStack {
            Group {
                if let model { content(model) } else { ProgressView() }
            }
            .background(Color.lobbyBackground(scheme))
            .navigationTitle(profile.name)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("kidMode.done")
                }
            }
            .lobbyDestinations()
        }
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 460, minHeight: 520)
        #else
        .presentationDetents([.large])
        #endif
        .presentationBackground(Color.lobbyBackground(scheme))
        .task {
            let made = app.kidModeModel(for: profile)
            model = made
            await app.refreshKidsGlances()
            if let now = app.kidsGlances[profile.id] { made.heard(now) }
            if showsBasics { await made.loadPlan() }
        }
        .onChange(of: app.kidsGlances[profile.id]) { _, now in
            if let now { model?.heard(now) }
        }
    }

    private func content(_ model: KidModeModel) -> some View {
        @Bindable var model = model
        return ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Space.l) {
                header(model)
                modes(model)
                countdown(model)
                lengths(model)
                if model.hasOverride {
                    Button {
                        Task { await model.backToSchedule() }
                    } label: {
                        Label("Back to the schedule", systemImage: "calendar")
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("kidMode.schedule")
                }
                if showsBasics { basics(model) }
                if let problem = model.problem {
                    Text(problem)
                        .font(.subheadline)
                        .foregroundStyle(Color.lobbyFailure)
                        .accessibilityIdentifier("kidMode.problem")
                }
            }
            .frame(maxWidth: AppTheme.readableWidth)
            .padding(AppTheme.Space.l)
            .frame(maxWidth: .infinity)
        }
        .disabled(!model.canSet || model.isBusy)
        .animation(.default, value: model.hasOverride)
    }

    private func header(_ model: KidModeModel) -> some View {
        HStack(spacing: AppTheme.Space.m) {
            ProfileAvatar(profile: profile, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text("Right now")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.lobbySecondary)
                KidModeStatusText(now: model.now)
                    .font(.title3.weight(.semibold))
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("kidMode.status")
    }

    private func modes(_ model: KidModeModel) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: AppTheme.Space.m), GridItem(.flexible())], spacing: AppTheme.Space.m) {
            ForEach(KidModeText.modes, id: \.self) { mode in
                let isCurrent = model.now?.at.effectiveMode == mode && !(model.now?.at.waiting ?? false)
                Button {
                    Task { await model.set(mode) }
                } label: {
                    VStack(spacing: AppTheme.Space.s) {
                        Image(systemName: KidsModeText.symbol(mode))
                            .font(.title)
                            .frame(height: 32)
                        Text(KidsModeText.name(mode))
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 96)
                    .padding(.vertical, AppTheme.Space.s)
                    .foregroundStyle(isCurrent ? Color.lobbyAccent(scheme) : Color.primary)
                    .background(
                        isCurrent ? Color.lobbySelection(scheme) : Color.lobbySurface(scheme),
                        in: RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.lobbyPill)
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
                .accessibilityLabel(KidsModeText.name(mode))
                .accessibilityIdentifier("kidMode.\(KidsModeText.name(mode))")
            }
        }
        .sensoryFeedback(.success, trigger: model.lastSet)
    }

    /// "Turn off with countdown": while one runs, its time left with Cancel and Now; else the length
    /// chips and one button. What it then does lasts as Nothing does, for the length chosen below.
    private func countdown(_ model: KidModeModel) -> some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: AppTheme.Space.s) {
            Text("Turn off with countdown")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.lobbySecondary)
            if model.countdown != nil {
                VStack(alignment: .leading, spacing: AppTheme.Space.m) {
                    KidModeStatusText(now: model.now, prefersCountdown: true)
                        .font(.title2.weight(.bold))
                        .accessibilityIdentifier("kidMode.countdown")
                    HStack(spacing: AppTheme.Space.m) {
                        Button { Task { await model.cancelCountdown() } } label: {
                            Label("Cancel", systemImage: "xmark")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("kidMode.countdown.cancel")
                        Button { Task { await model.turnOffNow() } } label: {
                            Label("Now", systemImage: "moon.zzz.fill")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(ProminentButtonStyle())
                        .accessibilityIdentifier("kidMode.countdown.now")
                    }
                }
                .padding(AppTheme.Space.m)
                .background(Color.lobbySurface(scheme), in: RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous))
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: AppTheme.Space.s)], alignment: .leading, spacing: AppTheme.Space.s) {
                    ForEach(KidsTurnOffText.minuteChoices, id: \.self) { minutes in
                        let isOn = !model.isCustomCountdown && model.countdownMinutes == minutes
                        chip("\(minutes) min", isOn: isOn, id: "kidMode.countdown.\(minutes)") {
                            model.isCustomCountdown = false
                            model.countdownMinutes = minutes
                        }
                    }
                    chip("Other…", isOn: model.isCustomCountdown, id: "kidMode.countdown.other") { model.isCustomCountdown = true }
                }
                if model.isCustomCountdown {
                    Stepper(value: $model.countdownMinutes, in: 1...120) {
                        Text("\(model.countdownMinutes) minutes")
                    }
                    .accessibilityIdentifier("kidMode.countdown.stepper")
                }
                Button {
                    Task { await model.turnOff(inMinutes: model.countdownMinutes) }
                } label: {
                    Label("Turn Off in \(model.countdownMinutes) min", systemImage: "timer")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(ProminentButtonStyle())
                .accessibilityIdentifier("kidMode.countdown.start")
                Text("Their screen counts down, and Lobby then rests for the length chosen below.")
                    .font(.footnote)
                    .foregroundStyle(.lobbySecondary)
            }
        }
        .animation(.default, value: model.countdown)
    }

    private func chip(_ title: String, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isOn ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, AppTheme.Space.s)
                .foregroundStyle(isOn ? Color.lobbyOnAccent : Color.primary)
                .background(isOn ? Color.lobbyAccent(.dark) : Color.lobbyChip(scheme), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.lobbyPill)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func lengths(_ model: KidModeModel) -> some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: AppTheme.Space.s) {
            Text("For how long")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.lobbySecondary)
            // Chips wrap to the width instead of scrolling: all five are in sight.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: AppTheme.Space.s)], alignment: .leading, spacing: AppTheme.Space.s) {
                ForEach(model.lengthChoices) { choice in
                    let isOn = model.length == choice
                    Button { model.length = choice } label: {
                        Text(choice.title)
                            .font(.subheadline.weight(isOn ? .semibold : .regular))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, AppTheme.Space.s)
                            .foregroundStyle(isOn ? Color.lobbyOnAccent : Color.primary)
                            .background(isOn ? Color.lobbyAccent(.dark) : Color.lobbyChip(scheme), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.lobbyPill)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("kidMode.length.\(choice.title)")
                }
            }
            if model.length == .untilTime {
                DatePicker("Until", selection: $model.untilTime, displayedComponents: .hourAndMinute)
                    .accessibilityIdentifier("kidMode.until")
            }
            Text(model.length == .nextSwitch ? "Holds until the schedule changes next." : model.length == .tonight ? "Holds until midnight." : "Applies when you choose a mode.")
                .font(.footnote)
                .foregroundStyle(.lobbySecondary)
        }
    }

    private func basics(_ model: KidModeModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let plan = model.plan {
                Toggle("Music and Audiobooks", isOn: Binding(get: { plan.music }, set: { on in Task { await model.setMusic(on) } }))
                    .padding(AppTheme.Space.m)
                    .accessibilityIdentifier("kidMode.music")
                Divider().padding(.leading, AppTheme.Space.m)
                Toggle("Lock to Lobby", isOn: Binding(get: { plan.lockToLobby }, set: { on in Task { await model.setLock(on) } }))
                    .padding(AppTheme.Space.m)
                    .accessibilityIdentifier("kidMode.lock")
                Divider().padding(.leading, AppTheme.Space.m)
            }
            NavigationLink(value: Route.viewer(profile.id)) {
                HStack {
                    Text("More…")
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.lobbySecondary)
                }
                .padding(AppTheme.Space.m)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("kidMode.more")
        }
        .background(Color.lobbySurface(scheme), in: RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous))
    }
}

/// "Kids right now" on Home: one card per child, its mode in words. A tap opens the quick sheet.
struct KidsRightNowRow: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @State private var setting: Profile?

    var body: some View {
        let kids = app.kidsToSet
        if !kids.isEmpty {
            VStack(alignment: .leading, spacing: AppTheme.Space.s) {
                Text("Kids right now")
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, AppTheme.Space.page)
                    .accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    HStack(spacing: AppTheme.Space.m) {
                        ForEach(kids) { kid in card(kid) }
                    }
                    .padding(.horizontal, AppTheme.Space.page)
                }
                .scrollIndicators(.hidden)
            }
            .accessibilityIdentifier("kidsNow.row")
            // The live channel tells a child's own device; a grown-up's learns by asking now and
            // then, and at once when a question comes in or a mode is set here.
            .task {
                while !Task.isCancelled {
                    await app.refreshKidsGlances()
                    do { try await Task.sleep(for: .seconds(20)) } catch { return }
                }
            }
            .sheet(item: $setting) { KidModeSheet(profile: $0) }
            // Siri learns the names of the kids.
            .onChange(of: kids.map(\.name), initial: true) { _, _ in KidModeIntentBridge.refreshShortcuts() }
        }
    }

    private func card(_ kid: Profile) -> some View {
        let now = app.kidsGlances[kid.id]
        return Button { setting = kid } label: {
            HStack(spacing: AppTheme.Space.m) {
                ProfileAvatar(profile: kid, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kid.name).font(.headline)
                    Text(KidModeText.status(now))
                        .font(.subheadline)
                        .foregroundStyle(.lobbySecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: now.map { KidsModeText.symbol($0.at.effectiveMode) } ?? "circle.dashed")
                    .font(.title3)
                    .foregroundStyle(.lobbySecondary)
                    .accessibilityHidden(true)
            }
            .padding(AppTheme.Space.m)
            .frame(width: 280, height: 88, alignment: .leading)
            .background(Color.lobbySurface(scheme), in: RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.lobbyPill)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kid.name), \(KidModeText.status(now))")
        .accessibilityHint("Set a mode")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("kidsNow.\(kid.name)")
    }
}

/// What holds for a child, in words; a countdown that waits counts down by the second, by the
/// server's clock: "Turning off in 4:32".
struct KidModeStatusText: View {
    let now: KidsNow?
    /// Only the countdown's words, without the mode before it.
    var prefersCountdown = false
    @Environment(AppModel.self) private var app

    var body: some View {
        if let countdown = now?.countdown {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let left = app.kidsTurnOff.left(countdown, other: app.remote.serverNowMs)
                if left > 0 {
                    Text(prefersCountdown ? KidsTurnOffText.parent(left: left) : "\(KidModeText.modeName(now)) · \(KidsTurnOffText.parent(left: left).lowercasedFirst)")
                } else {
                    Text("Resting")
                }
            }
        } else {
            Text(KidModeText.status(now))
        }
    }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
