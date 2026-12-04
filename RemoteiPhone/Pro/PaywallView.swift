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
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.presentPro) private var presentPro
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let selected: Plan = .lifetime
    @State private var shown = false
    @State private var restoring = false
    /// Keeps the offer on screen while the paywall slides away after a purchase.
    @State private var justBought = false
    /// The feature playing on the display.
    @State private var page = 0
    @State private var held = false

    var body: some View {
        Group {
            if case .pro(let source) = store.access, !justBought {
                owned(source)
            } else {
                offer
            }
        }
        .background(theme.sheetBackground)
        .overlay(alignment: .topTrailing) { closeButton }
        .task {
            try? await Task.sleep(for: .milliseconds(60))
            shown = true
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
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 22) {
                    header
                        .id("top")
                        .reveal(shown, order: 0, reduceMotion: reduceMotion)
                    features { index in
                        held = true
                        withAnimation(Motion.easeOut(0.32)) { page = index }
                        withAnimation(.spring(duration: 0.5, bounce: 0)) { proxy.scrollTo("top", anchor: .top) }
                    }
                    .reveal(shown, order: 1, reduceMotion: reduceMotion)
                }
                .padding(.horizontal, 16)
                .padding(.top, 56)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            Shelf(title: "Your plan", innerRadius: Radius.card) {
                ProStatusTag()
            } content: {
                ProShowcase(page: $page, held: $held)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(headline)
                    .font(.title2.bold())
                    .foregroundStyle(theme.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                if let subheadline {
                    Text(subheadline)
                        .font(.subheadline)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headline: String {
        switch context {
        case .trialEnded: return "Your trial has ended"
        case .locked(let feature): return feature.lockedHeadline
        case .browse:
            switch store.access {
            case .trialNotStarted: return "7 days free, then pay once"
            case .trial: return "Keep everything after the trial"
            default: return "Get the whole remote"
            }
        }
    }

    /// One short line, only when it adds something the status light doesn't say.
    private var subheadline: String? {
        switch store.access {
        case .trialNotStarted: return "Starts when you first connect. No payment needed."
        case .trial(let end): return "Ends \(end.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))."
        default: return context == .trialEnded ? "Keep Pro, or carry on free." : nil
        }
    }

    /// Each feature is a row you can tap to play it on the display.
    private func features(show: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 14) {
            Shelf("What Pro adds") {
                Card {
                    ForEach(Array(ProFeature.allCases.enumerated()), id: \.element.id) { index, feature in
                        if index > 0 { RowDivider() }
                        Button { show(index) } label: {
                            HStack(spacing: 0) {
                                ProFeatureRow(feature: feature, compact: true)
                                LED(color: page == index ? theme.good : .clear)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(IconButtonStyle())
                    }
                }
            }
            Shelf("Always free") {
                Card {
                    Text(ProFeature.freeSummary)
                        .font(.footnote)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                // The same titled tray as every other group: what it is on the left, the price on the right.
                Shelf(title: "One time · No subscription", innerRadius: KeyMetrics.keyRadius, inset: KeyMetrics.gap) {
                    if let price = store.price(selected) {
                        Text(price)
                            .font(Faces.label(12).weight(.semibold))
                            .foregroundStyle(theme.foreground)
                            .monospacedDigit()
                    } else {
                        ProgressView().controlSize(.mini)
                    }
                } content: {
                    Button {
                        Task {
                            // Set first: the purchase unlocks Pro before it returns, and the
                            // "owned" page mustn't flash up behind the closing paywall.
                            justBought = true
                            if await store.purchase(selected) {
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
                        } else {
                            Text(ctaTitle)
                        }
                    }
                    .buttonStyle(ProButtonStyle(tray: false))
                    .disabled(store.price(selected) == nil || store.purchaseInFlight != nil)
                }

                if store.productsFailed && !store.isTestBuild {
                    Button("Couldn't reach the App Store. Try again") {
                        Task { await store.loadProducts() }
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.accent)
                }

                Text(ctaNote)
                    .font(.caption)
                    .foregroundStyle(theme.secondary)
                    .multilineTextAlignment(.center)
            }

            if showsContinueFree {
                Button("Continue with Free") { close() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .contentShape(Rectangle())
                    .buttonStyle(IconButtonStyle())
            }

            HStack(spacing: 18) {
                Button(restoring ? "Restoring…" : "Restore purchases") {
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
            .font(Faces.label(10))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(theme.secondary)
            .frame(minHeight: 24)
        }
        .padding(.horizontal, 16)
        .padding(.top, 60)
        .padding(.bottom, 6)
        .background(alignment: .top) { FooterVeil(color: theme.sheetBackground) }
    }

    private var showsContinueFree: Bool {
        if case .free = store.access { return true }
        return context == .trialEnded
    }

    private var ctaTitle: String { "Unlock Pro" }

    private var ctaNote: String { "Yours for good, on all your devices." }

    // MARK: Already Pro

    private func owned(_ source: ProSource) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 18) {
                    Shelf(title: "Your plan", innerRadius: Radius.card) {
                        ProStatusTag()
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
                                LED(color: theme.good)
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
