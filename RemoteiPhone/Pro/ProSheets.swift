import RemoteKit
import SwiftUI

/// Shown once, right after the first successful connection: the trial has started.
struct TrialStartedSheet: View {
    @Environment(ProStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var endDay: String {
        guard case .trial(let end) = store.access else { return "next week" }
        return end.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 18) {
                        Shelf(title: "Your plan", innerRadius: Radius.card) {
                            ProStatusTag()
                        } content: {
                            ProDisplay()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Your 7-day free trial has started")
                                .font(.title2.bold())
                                .foregroundStyle(theme.foreground)
                            Text("Everything in Couch Remote is unlocked until \(endDay). No payment, nothing to cancel.")
                                .font(.subheadline)
                                .foregroundStyle(theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 4)
                    }
                    .reveal(shown, order: 0, reduceMotion: reduceMotion)

                    Shelf("Try these while you're here") {
                        Card {
                            ForEach(Array(ProFeature.allCases.filter { $0 != .future }.enumerated()), id: \.element.id) { index, feature in
                                if index > 0 { RowDivider() }
                                ProFeatureRow(feature: feature)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 13)
                            }
                        }
                    }
                    .reveal(shown, order: 1, reduceMotion: reduceMotion)

                    Text("Most of these live under the ••• button on the remote. Anything marked PRO stays with a Pro plan after the trial.")
                        .font(.footnote)
                        .foregroundStyle(theme.secondary)
                        .padding(.horizontal, 4)
                        .reveal(shown, order: 2, reduceMotion: reduceMotion)
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)

            Button("Start using Couch Remote") { dismiss() }
                .buttonStyle(ProButtonStyle())
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .background(theme.sheetBackground)
        .task {
            try? await Task.sleep(for: .milliseconds(60))
            shown = true
        }
    }
}

/// The bottom sheet right after a purchase: it worked, it's for good, and thanks.
struct PurchasedSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Shelf(title: "Your plan", innerRadius: Radius.card) {
                StatusTag(text: "PRO · YOURS", color: theme.good)
            } content: {
                ProDisplay(icon: 56)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(theme.good))
                            .padding(14)
                            // Lands a beat after the sheet, with a small settle.
                            .scaleEffect(shown || reduceMotion ? 1 : 0.6)
                            .opacity(shown ? 1 : 0)
                            .animation(.spring(duration: 0.4, bounce: 0.25).delay(0.15), value: shown)
                            .accessibilityHidden(true)
                    }
            }
            .reveal(shown, order: 0, reduceMotion: reduceMotion)

            VStack(alignment: .leading, spacing: 6) {
                Text("Pro is yours")
                    .font(.title2.bold())
                    .foregroundStyle(theme.foreground)
                Text("Every Pro feature is unlocked for good, on this iPhone and any other signed in to your Apple ID. Thank you for supporting Couch Remote.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
            .reveal(shown, order: 1, reduceMotion: reduceMotion)

            Spacer(minLength: 8)
            Button("Done") { dismiss() }
                .buttonStyle(ProButtonStyle())
                .reveal(shown, order: 2, reduceMotion: reduceMotion)
        }
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.sheetBackground)
        .task {
            try? await Task.sleep(for: .milliseconds(60))
            shown = true
        }
    }
}

/// Shown once to people who installed the app while it was free.
struct EarlySupporterSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Shelf(title: "Your plan", innerRadius: Radius.card) {
                StatusTag(text: "EARLY SUPPORTER", color: theme.good)
            } content: {
                ProDisplay(icon: 56)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Pro is yours, free")
                    .font(.title2.bold())
                    .foregroundStyle(theme.foreground)
                Text("Couch Remote now has a Pro plan. You were here when it was free, so every Pro feature stays unlocked for you, now and later. Thank you for being early.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
            Spacer(minLength: 8)
            Button("Thanks!") { dismiss() }
                .buttonStyle(ProButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.sheetBackground)
    }
}

/// Free plan with several paired Macs: pick the one that stays usable.
struct FreeMacPicker: View {
    let macs: [PairedMac]
    @Environment(ProStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.presentPro) private var presentPro

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Pick your free Mac")
                    .font(.title2.bold())
                    .foregroundStyle(theme.foreground)
                Text("The free version works with one Mac. Your other Macs stay paired and unlock again with Pro.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Shelf(title: "Your Macs") {
                Text("\(macs.count)")
                    .font(Faces.label(10.5))
                    .tracking(1)
                    .foregroundStyle(theme.secondary)
            } content: {
                Card {
                    ForEach(Array(macs.enumerated()), id: \.element.id) { index, mac in
                        if index > 0 { RowDivider() }
                        Button {
                            withAnimation(Motion.quick) { store.freeMacID = mac.macID }
                            Analytics.capture(.freeMacChosen, ["from": "picker"])
                        } label: {
                            let chosen = store.freeMac(among: macs) == mac.macID
                            HStack(spacing: 12) {
                                Image(systemName: mac.symbolName)
                                    .frame(width: 24)
                                Text(mac.displayName)
                                    .lineLimit(1)
                                Spacer()
                                if chosen {
                                    StatusTag(text: "FREE", color: theme.good)
                                } else {
                                    ProPill(locked: true)
                                }
                            }
                            .font(.body)
                            .foregroundStyle(theme.foreground)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer(minLength: 0)

            Button("Done") { dismiss() }
                .buttonStyle(ProButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .background(theme.sheetBackground)
        .onAppear {
            if store.freeMacID == nil { store.freeMacID = store.freeMac(among: macs) }
        }
    }
}
