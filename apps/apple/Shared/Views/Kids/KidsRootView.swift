// SPDX-License-Identifier: MPL-2.0
import LobbyKit
import SwiftUI

/// The app for a kids viewer: the regular one, simpler, larger and richer in colour. Four places, a
/// page per title, and no way to anything else but through a grown-up.
struct KidsRootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.motion) private var motion
    @State private var openedWatch = false

    var body: some View {
        // When and what: resting, listening or asking shows no library at all.
        let screen = app.kidsControl.screen
        if screen.showsFilms {
            library
                .overlay(alignment: .top) { KidsCountdown() }
        } else if screen == .listening, app.kidsControl.now?.at.listening == true {
            // Only listening lands on the stories, the one place there is.
            KidsListeningRoot()
                .overlay(alignment: .top) { KidsCountdown() }
                .environment(\.lobbyIsPlayful, true)
                .preferredColorScheme(.dark)
        } else {
            KidsControlPage(screen: screen)
                .environment(\.lobbyIsPlayful, true)
                .preferredColorScheme(.dark)
        }
    }

    private var library: some View {
        @Bindable var app = app
        let sections = app.kidsSections
        let video = !app.kidsLibrary.movies.isEmpty || !app.kidsLibrary.series.isEmpty
        let audio = sections.contains(.stories) && (!app.kidsMusic.books.isEmpty || !app.kidsMusic.albums.isEmpty)
        let selected = sections.contains(app.kidsSection) ? app.kidsSection : .home
        let section = selected == .home && !video && audio ? .stories : selected
        let choosing = section == .home && video && audio && !openedWatch
        let selection = Binding(get: { section }, set: { next in
            openedWatch = false
            app.kidsSection = next
        })
        return NavigationStack(path: $app.kidsPath) {
            Group {
                if choosing {
                    KidsHomeChoice {
                        withAnimation(motion.animation(.section)) { openedWatch = true }
                    } listen: {
                        app.kidsSection = .stories
                    }
                } else if section == .stories {
                    KidsStoriesPage()
                } else {
                    KidsSectionView(section: section)
                }
            }
                .modifier(KidsSectionArrival(section: section))
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: AppTheme.Space.s) {
                        KidsListeningBar()
                        KidsTabBar(sections: sections, selection: selection)
                    }
                    .animation(motion.animation(.open), value: app.music.player.isActive)
                }
                .kidsWithoutBars()
                .navigationDestination(for: KidsRoute.self) { route in
                    KidsDestination(route: route)
                }
                #if os(macOS)
                .returns(isInFront: app.kidsPath.isEmpty)
                #endif
        }
        .opensFromTiles()
        .onChange(of: app.activeProfile?.id) { openedWatch = false }
        .environment(\.lobbyIsPlayful, true)
        .sensoryFeedback(.selection, trigger: app.kidsSection)
        // Pages of deep colour, by day too: white words, light clock, dark glass.
        .preferredColorScheme(.dark)
        .sheet(item: $app.grownUpNotice) { KidsGrownUpNotice(notice: $0) }
        .alert(
            "Time for something else", isPresented: Binding(get: { app.kidsNotice != nil }, set: { if !$0 { app.kidsNotice = nil } })
        ) {
            Button("OK") { app.kidsNotice = nil }
        } message: {
            Text("The film waits for you, right where you stopped.")
        }
    }
}

/// Only listening: the stories, with their pages, and what plays at the foot.
private struct KidsListeningRoot: View {
    @Environment(AppModel.self) private var app
    @Environment(\.motion) private var motion
    @State private var path: [KidsRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            KidsStoriesPage(onlyListening: true)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    KidsListeningBar()
                        .padding(.bottom, AppTheme.Space.s)
                        .animation(motion.animation(.open), value: app.music.player.isActive)
                }
                .kidsWithoutBars()
                .navigationDestination(for: KidsRoute.self) { route in
                    KidsDestination(route: route)
                }
        }
        .opensFromTiles()
    }
}

/// Where a tap on the kids screens leads: a story, a category, or a film or series.
private struct KidsDestination: View {
    let route: KidsRoute
    @Environment(AppModel.self) private var app
    @Environment(\.motion) private var motion

    var body: some View {
        Group {
            if let listing = route.listing {
                KidsListingView(listing: listing)
            } else if let story = route.storyID {
                KidsStoryView(storyID: story)
            } else if let category = route.categoryID {
                KidsCategoryView(categoryID: category)
            } else {
                KidsTitleView(route: route)
            }
        }
        .opensPage(route)
        // What plays stays with the child on every page: the big bar, and a tap opens the player.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            KidsListeningBar()
                .padding(.bottom, AppTheme.Space.s)
                .animation(motion.animation(.open), value: app.music.player.isActive)
        }
    }
}

/// The bar: the places on dark glass, larger than the regular app's.
private struct KidsTabBar: View {
    let sections: [KidsSection]
    @Binding var selection: KidsSection
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.motion) private var motion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ScaledMetric(relativeTo: .headline) private var scale: CGFloat = 1

    private var isWide: Bool { sizeClass == .regular }
    private var height: CGFloat { (isWide ? 92 : 80) * scale }
    private var symbolSize: CGFloat { (isWide ? 28 : 25) * scale }
    /// On a phone the tabs share the width; in a wide window the bar is as wide as its tabs.
    private var tabWidth: CGFloat { isWide ? 140 * scale : .infinity }
    private var isSelected: KidsSection { sections.contains(selection) ? selection : .home }

    var body: some View {
        HStack(spacing: AppTheme.Space.xs) {
            ForEach(sections, id: \.self) { section in
                tab(section)
            }
        }
        .padding(7)
        .frame(height: height)
        .background {
            let shape = RoundedRectangle(cornerRadius: KidsTheme.barRadius, style: .continuous)
            if reduceTransparency {
                shape.fill(Color.lobbySurface(.dark))
            } else {
                shape.fill(.ultraThinMaterial)
                    .background(Color.black.opacity(0.3), in: shape)
            }
        }
        .shadow(color: KidsTheme.shadow, radius: 14, y: 6)
        .padding(.horizontal, AppTheme.Space.m)
        .padding(.bottom, isWide ? AppTheme.Space.l : AppTheme.Space.s)
        // Larger text makes it larger, up to where the names still fit beside each other.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func tab(_ section: KidsSection) -> some View {
        let isSelected = section == self.isSelected
        let name = section == .stories ? "Listen" : section.name
        return Button {
            selection = section
        } label: {
            VStack(spacing: AppTheme.Space.xs) {
                Image(systemName: section.symbol)
                    .font(.system(size: symbolSize, weight: .semibold))
                    .frame(height: symbolSize * 1.15)
                    .foregroundStyle(isSelected ? KidsTheme.tab(section.theme) : KidsTheme.words)
                Text(name)
                    .font((isWide ? Font.headline : .subheadline).weight(isSelected ? .bold : .semibold))
                    .foregroundStyle(KidsTheme.words)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: tabWidth, maxHeight: .infinity)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: KidsTheme.barRadius - 7, style: .continuous).fill(Color.white.opacity(0.16))
                        .transition(.opacity)
                }
            }
            .animation(motion.animation(.change), value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.lobbyPill)
        .frame(maxWidth: tabWidth)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("kids.tab.\(section.rawValue)")
        .accessibilityShowsLargeContentViewer {
            Label(name, systemImage: section.symbol)
        }
    }
}

extension View {
    /// The kids screens fill the window: no bar above them, and no way out in one.
    func kidsWithoutBars() -> some View {
        modifier(WithoutBars())
    }
}

private struct WithoutBars: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        // The window's own buttons stay, on the page's colour.
        content
            .toolbar(removing: .title)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .navigationBarBackButtonHidden()
        #else
        content.toolbar(.hidden, for: .navigationBar)
        #endif
    }
}

/// Another of the four places, over the page's own colours.
private struct KidsSectionArrival: ViewModifier {
    let section: KidsSection

    func body(content: Content) -> some View {
        content
            .modifier(FadesIn())
            .id(section)
    }
}

/// What a grown-up reads who cannot leave from here.
private struct KidsGrownUpNotice: View {
    let notice: GrownUpNotice
    @Environment(AppModel.self) private var app

    var body: some View {
        LobbySheet(title: "For Grown-ups") {
            ScrollView {
                VStack(spacing: AppTheme.Space.l) {
                    Image(systemName: notice == .bound ? AppSymbol.devices : AppSymbol.secret)
                        .font(.system(size: 48))
                        .foregroundStyle(.lobbySecondary)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(text)
                        .foregroundStyle(.lobbySecondary)
                    // Only here, behind the grown-up check: the child is never asked about it.
                    if notice == .bound, app.places.lacksLocation {
                        Text(Self.noLocation)
                            .foregroundStyle(.lobbySecondary)
                            .accessibilityIdentifier("kids.notice.noLocation")
                    }
                    // A device for a child never reaches Settings: its lock is set up here, past
                    // the grown-up's check.
                    if notice == .bound, let lock = app.environment.kidsLock {
                        KidsLockSetUp(lock: lock)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: AppTheme.readableWidth)
                .padding(AppTheme.Space.xl)
                .frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("kids.notice.\(notice.rawValue)")
        }
    }

    private var title: String {
        switch notice {
        case .bound:
            app.activeProfile.flatMap { $0.name.isEmpty ? nil : "This device is for \($0.name)" } ?? "This device is for a child"
        case .noPasscode: Self.hasNoPasscode
        }
    }

    #if os(macOS)
    private static let noLocation = "The plan has places, but Lobby may not use this Mac's location, so it cannot tell where it is. The places do not count until it may, unless the plan says what holds then. Allow it in System Settings, Privacy & Security, Location Services."
    #else
    private static let noLocation = "The plan has places, but Lobby may not use this device's location, so it cannot tell where it is. The places do not count until it may, unless the plan says what holds then. Allow it in the Settings app, Privacy & Security, Location Services, Lobby: While Using the App."
    #endif

    #if os(macOS)
    private static let hasNoPasscode = "This Mac has no password"
    private static let noPasscode = "Lobby leaves the kids screens only for a grown-up, who proves it with Touch ID or the Mac's password. Set a password in System Settings first, then come back here."
    #else
    private static let hasNoPasscode = "This device has no passcode"
    private static let noPasscode = "Lobby leaves the kids screens only for a grown-up, who proves it with the device's passcode or Face ID. Set a passcode in the Settings app first, then come back here."
    #endif

    private var text: String {
        switch notice {
        case .bound:
            "A manager changes that from their own device: in Devices and Viewers, open this device and choose who it is for."
        case .noPasscode:
            Self.noPasscode
        }
    }
}
