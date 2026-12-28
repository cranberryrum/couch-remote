import RemoteKit
import StoreKit
import SwiftUI

enum Legal {
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacy = URL(string: "https://github.com/cranberryrum/couch-remote/blob/main/PRIVACY.md")!
}

/// The one paywall: what Pro includes, what stays free, one price, one button.
struct PaywallView: View {
    let context: PaywallContext
    /// Called when the paywall closes without a purchase.
    var onDecline: () -> Void = {}

    @Environment(ProStore.self) private var store
    @Environment(\.theme) private var baseTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.presentPro) private var presentPro
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let selected: Plan = .lifetime
    @State private var shown = false
    @State private var restoring = false
    /// Keeps the offer on screen while the paywall slides away after a purchase.
    @State private var justBought = false
    /// The feature the live remote is playing: the one you tapped, if you tapped a locked one.
    @State private var scene: Int
    @State private var held: Bool
    // For the usage events.
    @State private var openedAt = ContinuousClock.now
    @State private var featuresViewed = 0
    @State private var offered = false

    init(context: PaywallContext, onDecline: @escaping () -> Void = {}) {
        self.context = context
        self.onDecline = onDecline
        if case .locked(let feature) = context {
            _scene = State(initialValue: ProFeature.demoOrder.firstIndex(of: feature) ?? 0)
            _held = State(initialValue: true)
        } else {
            _scene = State(initialValue: 0)
            _held = State(initialValue: false)
        }
    }

    /// While the remote plays Night mode, the whole paywall dims with it.
    private var playingNight: Bool {
        ProFeature.demoOrder[scene] == .nightMode && !(store.access.isPaidOrGifted && !justBought)
    }

    private var theme: Theme {
        var theme = baseTheme
        if playingNight { theme.night = true }
        return theme
    }

    var body: some View {
        Group {
            if case .pro(let source) = store.access, !justBought {
                owned(source)
            } else {
                offer
            }
        }
        .background(theme.sheetBackground)
        // Scrolled content fades out under the status bar and the close button.
        .overlay(alignment: .top) {
            LinearGradient(stops: [.init(color: theme.sheetBackground, location: 0.55),
                                   .init(color: theme.sheetBackground.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 64)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topTrailing) { closeButton }
        .environment(\.theme, theme)
        // The sheet's status bar keeps the day colours, so it steps away while Night plays.
        .statusBarHidden(playingNight && !baseTheme.night)
        .animation(Motion.easeOut(0.45), value: playingNight)
        .task {
            try? await Task.sleep(for: .milliseconds(60))
            shown = true
        }
        .onAppear {
            // Pro already: this is the plan page, not an offer.
            guard !offered, !store.access.isPaidOrGifted else { return }
            offered = true
            openedAt = .now
            Analytics.capture(.paywallShown, context.analytics)
        }
        .onDisappear {
            guard offered else { return }
            offered = false
            var properties = context.analytics
            properties["seconds"] = Analytics.seconds(since: openedAt)
            properties["features_viewed"] = featuresViewed
            properties["last_feature"] = ProFeature.demoOrder[scene].analyticsName
            properties["bought"] = store.access.isPaidOrGifted
            Analytics.capture(.paywallClosed, properties)
        }
        .onChange(of: scene) { _, now in
            // `held` is set by a person's swipe or arrow, and cleared before the demo moves on by itself.
            guard held else { return }
            featuresViewed += 1
            var properties = context.analytics
            properties["viewed"] = ProFeature.demoOrder[now].analyticsName
            Analytics.capture(.paywallFeatureViewed, properties)
        }
        .onChange(of: store.productsFailed, initial: true) { _, failed in
            if failed { Analytics.captureOncePerLaunch(.paywallPriceFailed) }
        }
        .alert(
            "Couldn't complete that",
            isPresented: Binding(get: { store.purchaseError != nil }, set: { if !$0 { store.purchaseError = nil } })
        ) {
            Button("OK", role: .cancel) { store.purchaseError = nil }
        } message: {
            Text(store.purchaseError ?? "")
        }
    }

    private var closeButton: some View {
        Button {
            close()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(theme.secondary)
                .frame(width: 30, height: 30)
                .background(KeyFace(pressed: false, radius: 15, outlined: true))
                .shadow(color: .black.opacity(theme.night ? 0.4 : 0.08), radius: 6, y: 2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(IconButtonStyle())
        .accessibilityLabel("Close")
        .padding(.top, 10)
        .padding(.trailing, 10)
    }

    private func close() {
        if !store.access.isPaidOrGifted { onDecline() }
        dismiss()
    }

    // MARK: Offer

    private var offer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                    .reveal(shown, order: 0, reduceMotion: reduceMotion)
                ProLiveRemote(scene: $scene, held: $held)
                    .reveal(shown, order: 1, reduceMotion: reduceMotion)
                ProFeatureCaption(scene: $scene, held: $held)
                    .reveal(shown, order: 2, reduceMotion: reduceMotion)
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .padding(.bottom, 16)
            .readableColumn()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
    }

    /// The brand line and a two-line headline: the deal, in four words where it can be.
    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(headline.0).foregroundStyle(theme.foreground)
                Text(headline.1).foregroundStyle(theme.secondary)
            }
            .font(.system(size: 26, weight: .bold))
            .tracking(-0.5)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 2)
        .padding(.trailing, 44) // clear of the close button
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headline: (String, String) {
        switch context {
        case .trialEnded: ("Keep the whole remote.", "Pay only once.")
        default: ("Get the whole remote.", "Pay only once.")
        }
    }

    /// The deal under the button, in one line.
    private var terms: String {
        let price = store.price(selected) ?? "one price"
        switch store.access {
        // Say what you pay and when, then the thing no subscription app can say.
        case .trialNotStarted: return "Free for 7 days, then \(price) once. No subscription."
        case .trial(let end): return "Free until \(end.formatted(.dateTime.day().month(.abbreviated))), then \(price) once. No subscription."
        default: return "\(price) once. No subscription, no account."
        }
    }

    // MARK: Footer

    /// Kept short: the button with the price, then one line of small links.
    private var footer: some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    // Set first: the purchase unlocks Pro before it returns, and the
                    // "owned" page mustn't flash up behind the closing paywall.
                    justBought = true
                    if await store.purchase(selected, from: context) {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        // The paywall steps aside for a thank-you sheet (queued, so it
                        // rises once the paywall has gone).
                        presentPro(.purchased)
                        dismiss()
                    } else {
                        justBought = false
                    }
                }
            } label: {
                if store.purchaseInFlight != nil {
                    ProgressView().tint(theme.night ? Color(hex: 0x161617) : .white)
                } else if let price = store.price(selected) {
                    Text("Unlock Pro · \(price)").monospacedDigit()
                } else {
                    Text("Unlock Pro")
                }
            }
            .buttonStyle(ProButtonStyle(tray: false))
            .disabled(store.price(selected) == nil || store.purchaseInFlight != nil)

            Text(terms)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(theme.secondary)
                .multilineTextAlignment(.center)

            if store.productsFailed {
                Button("Couldn't reach the App Store. Try again") {
                    Task { await store.loadProducts() }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.accent)
            }

            HStack(spacing: 14) {
                if showsContinueFree {
                    Button("Continue free") { close() }
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.foreground)
                }
                Button(restoring ? "Restoring…" : "Restore") {
                    restoring = true
                    Task {
                        _ = await store.restore()
                        restoring = false
                    }
                }
                .disabled(restoring)
                Link("Terms", destination: Legal.terms)
                Link("Privacy", destination: Legal.privacy)
            }
            .font(.footnote)
            .foregroundStyle(theme.secondary)
            .buttonStyle(IconButtonStyle())
            .frame(minHeight: 30)
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 2)
        .readableColumn()
        .background(alignment: .top) { FooterVeil(color: theme.sheetBackground) }
    }

    private var showsContinueFree: Bool {
        if case .free = store.access { return true }
        return context == .trialEnded
    }

    // MARK: Already Pro

    private func owned(_ source: ProSource) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 18) {
                    Shelf(title: "Your plan", innerRadius: Radius.card) {
                        ProStatusTag(light: false)
                    } content: {
                        ProDisplay()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(source == .earlySupporter ? "Pro is yours, free" : "You have Pro")
                            .font(.title2.bold())
                            .foregroundStyle(theme.foreground)
                        Text(ownedDetail(source))
                            .font(.subheadline)
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 4)
                }
                .reveal(shown, order: 0, reduceMotion: reduceMotion)

                Shelf("Unlocked") {
                    Card {
                        ForEach(Array(ProFeature.allCases.enumerated()), id: \.element.id) { index, feature in
                            if index > 0 { RowDivider() }
                            HStack(spacing: 0) {
                                ProFeatureRow(feature: feature, compact: true)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(theme.good)
                                    .accessibilityHidden(true)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                    }
                }
                .reveal(shown, order: 1, reduceMotion: reduceMotion)

                VStack(spacing: 10) {
                    Button("Done") { dismiss() }
                        .buttonStyle(ProButtonStyle())
                }
                .reveal(shown, order: 2, reduceMotion: reduceMotion)
            }
            .padding(.horizontal, 16)
            .padding(.top, 56)
            .padding(.bottom, 24)
            .readableColumn()
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func ownedDetail(_ source: ProSource) -> String {
        switch source {
        case .lifetime: "Everything is unlocked, for good. Thank you."
        case .earlySupporter: "You were here when Couch Remote was free, so every Pro feature stays unlocked for you, now and later. Thank you."
        }
    }
}

/// Behind the pinned footer: the page goes out of focus and fades as it slides under the price.
/// Two blur layers with staggered masks stand in for a true variable blur.
private struct FooterVeil: View {
    let color: Color

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22)], startPoint: .top, endPoint: .bottom))
            Rectangle().fill(.regularMaterial)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.12), .init(color: .black, location: 0.4)], startPoint: .top, endPoint: .bottom))
            LinearGradient(stops: [
                .init(color: color.opacity(0), location: 0),
                .init(color: color.opacity(0.7), location: 0.22),
                .init(color: color.opacity(0.94), location: 0.42),
                .init(color: color, location: 0.6),
            ], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
