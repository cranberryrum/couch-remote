import RemoteKit
import SwiftUI

/// About the creator: who made it, and where the thanks go.
struct AboutSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var showRequest = false
    @State private var sharesUsage = Analytics.isOn

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "Couch Remote \(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                avatar
                    .padding(.top, 28)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Made by \(Creator.name)")
                        .font(.title2.bold())
                        .foregroundStyle(theme.foreground)
                    Text("I built Couch Remote so I could watch from bed without getting up. It's open source, free to try, and Pro keeps the lights on. If it's useful to you, say hi.")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondary)
                }
                .reveal(shown, order: 1, reduceMotion: reduceMotion)

                Shelf("Find me") {
                    Card {
                    linkRow("globe", "Website", Creator.websiteLabel, Creator.website)
                    RowDivider()
                    linkRow("at", "X (Twitter)", Creator.twitterLabel, Creator.twitter)
                    RowDivider()
                    linkRow("chevron.left.forwardslash.chevron.right", "Source code", "GitHub", Creator.sourceCode)
                    }
                }
                .reveal(shown, order: 2, reduceMotion: reduceMotion)

                // A free app with no ads lives on ratings, so make leaving one a single tap.
                Shelf("Help it grow") {
                    Card {
                    linkRow("star", "Rate on the App Store", "", Creator.iPhoneAppReview)
                    RowDivider()
                    ShareLink(item: Creator.iPhoneAppStore) {
                        row("square.and.arrow.up", "Share the app", "")
                    }
                    .simultaneousGesture(TapGesture().onEnded { Analytics.capture(.aboutLinkTapped, ["link": "share_app"]) })
                    RowDivider()
                    Button { showRequest = true } label: {
                        row("lightbulb", "Request a feature", "", chevron: true)
                    }
                    .buttonStyle(.plain)
                    }
                }
                .reveal(shown, order: 3, reduceMotion: reduceMotion)

                Shelf("Privacy") {
                    Card {
                        Toggle(isOn: $sharesUsage) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Share usage data")
                                    .font(.body)
                                    .foregroundStyle(theme.foreground)
                                Text("Which features get used and what fails. Includes your IP address. Never what you type, or any names.")
                                    .font(.footnote)
                                    .foregroundStyle(theme.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(theme.accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .onChange(of: sharesUsage) { _, on in Analytics.isOn = on }
                    }
                }
                .reveal(shown, order: 4, reduceMotion: reduceMotion)

                Text(version)
                    .font(.footnote)
                    .foregroundStyle(theme.secondary)
                    .padding(.horizontal, 4)
                    .reveal(shown, order: 5, reduceMotion: reduceMotion)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(theme.sheetBackground)
        .sheet(isPresented: $showRequest) {
            FeatureRequestView()
                .environment(\.theme, theme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .sheetCorners()
                .presentationBackground(theme.sheetBackground)
                .preferredColorScheme(theme.colorScheme)
        }
        .onAppear { Analytics.capture(.aboutOpened) }
        .environment(\.openURL, OpenURLAction { url in
            let link = switch url {
            case Creator.website: "website"
            case Creator.twitter: "x"
            case Creator.sourceCode: "source_code"
            case Creator.iPhoneAppReview: "rate"
            default: "other"
            }
            Analytics.capture(.aboutLinkTapped, ["link": link])
            return .systemAction
        })
        .task {
            // Let the sheet's own slide-in start first, then bring the content in behind it.
            try? await Task.sleep(for: .milliseconds(50))
            shown = true
        }
    }

    /// Continuous ("smoothed") corners, a hairline edge so the yellow doesn't bleed into the dark sheet.
    private var avatar: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return Image("Creator")
            .resizable()
            .scaledToFill()
            .frame(width: 96, height: 96)
            .clipShape(shape)
            .overlay(shape.strokeBorder(theme.border, lineWidth: 1))
            .accessibilityLabel("Portrait of \(Creator.name)")
            // It arrives out of a soft blur and settles with a small, slightly springy scale-up.
            // Scale is the innermost modifier, so it takes the spring; opacity and blur take the ease-out.
            .scaleEffect(shown || reduceMotion ? 1 : 0.88, anchor: .topLeading)
            .animation(.spring(duration: 0.5, bounce: 0.18).delay(0.06), value: shown)
            .blur(radius: shown || reduceMotion ? 0 : 8)
            .opacity(shown ? 1 : 0)
            .animation(Motion.easeOut(0.35).delay(0.06), value: shown)
    }

    private func linkRow(_ symbol: String, _ title: String, _ detail: String, _ url: URL) -> some View {
        Link(destination: url) {
            row(symbol, title, detail)
        }
    }

    /// `chevron`: opens a page in the app rather than a link out.
    private func row(_ symbol: String, _ title: String, _ detail: String, chevron: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
            Text(title)
            Spacer(minLength: 8)
            Text(detail)
                .foregroundStyle(theme.secondary)
            Image(systemName: chevron ? "chevron.right" : "arrow.up.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.secondary)
        }
        .font(.body)
        .foregroundStyle(theme.foreground)
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

extension View {
    /// The About sheet, styled like the other sheets.
    func aboutSheet(isPresented: Binding<Bool>, theme: Theme) -> some View {
        sheet(isPresented: isPresented) {
            AboutSheet()
                .environment(\.theme, theme)
                .sheetDetents([.fraction(0.68), .large])
                .presentationDragIndicator(.visible)
                .sheetCorners()
                .presentationBackground(theme.sheetBackground)
                .preferredColorScheme(theme.colorScheme)
        }
    }
}

extension View {
    /// Fades up into place, `order` steps after the avatar (60 ms apart, so the whole thing lands in
    /// well under half a second). With Reduce Motion it only fades.
    func reveal(_ shown: Bool, order: Int, reduceMotion: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .animation(Motion.easeOut(0.38).delay(0.06 + 0.06 * Double(order)), value: shown)
    }
}
