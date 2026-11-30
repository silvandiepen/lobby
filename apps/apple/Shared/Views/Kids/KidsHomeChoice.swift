// SPDX-License-Identifier: MPL-2.0
import SwiftUI

/// Let a child choose an activity before seeing its library.
struct KidsHomeChoice: View {
    let watch: () -> Void
    let listen: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: AppTheme.Space.l) {
                    HStack {
                        KidsDoorMark(size: 52)
                        Spacer()
                        KidsAvatar()
                    }
                    Text("What would you like to do?")
                        .kidsHeading(38)
                        .kidsWords()
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: KidsTheme.gap) { choices }
                        VStack(spacing: KidsTheme.gap) { choices }
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, KidsTheme.margin)
                .padding(.vertical, AppTheme.Space.l)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .background(KidsTheme.page(contrast).ignoresSafeArea())
        .accessibilityIdentifier("kids.home.choice")
    }

    @ViewBuilder
    private var choices: some View {
        option("Watch", detail: "Movies and shows", symbol: "play.tv.fill", tint: .movies, action: watch)
        option("Listen", detail: "Stories and music", symbol: "headphones", tint: .stories, action: listen)
    }

    private func option(
        _ title: String, detail: String, symbol: String, tint: KidsTheme.Section, action: @escaping () -> Void
    ) -> some View {
        let color = KidsTheme.tab(tint)
        return Button(action: action) {
            VStack(spacing: AppTheme.Space.s) {
                Image(systemName: symbol)
                    .font(.system(size: 50, weight: .semibold))
                    .foregroundStyle(color)
                    .padding(.bottom, AppTheme.Space.s)
                    .accessibilityHidden(true)
                Text(title)
                    .kidsHeading(34)
                Text(detail)
                    .font(.headline)
                    .foregroundStyle(KidsTheme.words.opacity(0.82))
            }
            .kidsWords()
            .padding(AppTheme.Space.l)
            .frame(minWidth: 210, maxWidth: .infinity, minHeight: 178)
            .background {
                let shape = RoundedRectangle(cornerRadius: 28)
                shape.fill(color.opacity(0.12))
                    .overlay { shape.strokeBorder(color.opacity(0.35), lineWidth: 1) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 28))
        }
        .buttonStyle(.lobbyPill)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityIdentifier("kids.choose.\(title.lowercased())")
    }
}
