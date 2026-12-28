import RemoteKit
import SwiftUI
import WidgetKit

struct RootView: View {
    let client: RemoteClient
    let idle: IdleManager

    @AppStorage("nightMode") private var night = false
    @State private var home = HomePull()

    /// Connected (or getting back after a drop): the remote exists, whether it's up or put away.
    private var inSession: Bool {
        switch client.phase {
        case .connected, .reconnecting: true
        case .idle, .connecting: false
        }
    }

    /// The remote is up and in front.
    private var showsRemote: Bool { inSession && home.isPresented }

    var body: some View {
        let theme = Theme(night: night)
        GeometryReader { proxy in
            let screen = CGSize(width: proxy.size.width, height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
            ZStack(alignment: .topLeading) {
                MyMacsView(client: client, night: $night, home: home)
                    .allowsHitTesting(!home.isPresented)
                    .accessibilityHidden(home.isPresented)

                if inSession || home.isVisible {
                    RemoteStage(
                        expand: home.expand, pull: home.pull,
                        client: client, idle: idle, night: $night, home: home,
                        screen: screen, topInset: proxy.safeAreaInsets.top
                    )
                    .ignoresSafeArea(.container, edges: .top)
                }
            }
        }
        .onChange(of: inSession) { _, now in
            if now { home.present() } else { home.dismiss() }
        }
        .onAppear { if inSession { home.present(animated: false) } }
        .modifier(ProLifecycle(client: client, inSession: showsRemote, night: $night))
        .modifier(PairingLinks(client: client, home: home))
        .modifier(WidgetSync(client: client))
        .proPresenter(client: client)
        .environment(\.theme, theme)
        .background(theme.background.ignoresSafeArea())
        .animation(Motion.standard, value: night)
        .background(ActivityMonitor { idle.noteActivity() })
        .preferredColorScheme(theme.colorScheme)
        .reviewPrompt(inSession: showsRemote, endedWithProblem: client.notice != nil)
    }
}

/// Pairing links opened from outside the app (the Camera app scanning the Mac's QR code).
/// Same rule as "Pair another Mac": on the free plan, a new Mac replaces the old one. Re-pairing a Mac
/// that's already listed is always allowed.
///
/// Also the widgets' links: `couchremote://remote?mac=…` opens the remote on that Mac (or the
/// one used last), `couchremote://pro` the paywall.
private struct PairingLinks: ViewModifier {
    let client: RemoteClient
    let home: HomePull
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro
    /// A first Mac scanned with the Camera app: that skips the setup screen and its trial notice,
    /// so the same notice is shown here before pairing starts the trial.
    @State private var firstPairing: URL?
    /// Free plan: a new Mac scanned with the Camera app, and the Mac it would replace.
    @State private var replacement: URL?
    @State private var askingToReplace: PairedMac?

    func body(content: Content) -> some View {
        content
        .alert("Pair with this Mac?", isPresented: Binding(get: { firstPairing != nil }, set: { if !$0 { firstPairing = nil } }), presenting: firstPairing) { url in
            Button("Pair") { client.handle(url: url, method: "camera_app") }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(store.trialNotice)
        }
        .replaceMacAlert($askingToReplace) { old in
            if let replacement { client.handle(url: replacement, method: "camera_app", replacing: old.macID) }
        }
        .onOpenURL { url in
            let target: String = if PairingInvite(url: url) != nil { "pairing" } else {
                switch url.host {
                case "remote": "remote"
                case "pro": "pro"
                default: "other"
                }
            }
            Analytics.capture(.linkOpened, ["target": target])
            if url.scheme == "couchremote", url.host == "remote" {
                openRemote(url)
            } else if url.scheme == "couchremote", url.host == "pro" {
                presentPro(.paywall(.locked(.widgets)))
            } else if let invite = PairingInvite(url: url), client.mac(invite.macID) == nil,
                      let old = store.macToReplace(among: client.pairedMacs) {
                replacement = url
                askingToReplace = old
            } else if PairingInvite(url: url) != nil, store.access == .trialNotStarted {
                firstPairing = url
            } else {
                client.handle(url: url, method: "camera_app")
            }
        }
    }

    private func openRemote(_ url: URL) {
        let asked = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .first { $0.name == "mac" }?.value.flatMap(UUID.init)
        guard let id = asked.flatMap({ client.mac($0)?.macID }) ?? SharedPairings.defaultMac()?.macID ?? client.pairedMacs.first?.macID
        else { return }
        if store.isLocked(id, among: client.pairedMacs) {
            presentPro(.paywall(.locked(.macs)))
        } else if client.activeMac?.macID == id, client.isConnected {
            home.present()
        } else {
            client.connectFromLink(id)
        }
    }
}

/// Keeps the widgets current: they can't see the app, so it tells them (through the shared
/// Keychain) until when Pro is unlocked, and reloads them when that or the paired Macs change.
private struct WidgetSync: ViewModifier {
    let client: RemoteClient
    @Environment(ProStore.self) private var store

    /// Nil until the App Store has answered: a paying user looks free until then.
    private var proUntil: Date? {
        if !store.entitlementsLoaded, store.access == .free { return nil }
        return switch store.access {
        case .trialNotStarted, .pro: .distantFuture
        case .trial(let end): end
        case .free: .distantPast
        }
    }

    /// What the widgets show: each Mac's ID and name, and which was used last.
    private var macsSignature: String {
        client.pairedMacs.map { "\($0.macID)=\($0.displayName)" }.joined(separator: ",")
            + "|" + (client.activeMac?.macID.uuidString ?? "")
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: proUntil, initial: true) { _, until in
                guard let until else { return }
                SharedPairings.setProUntil(until)
                WidgetCenter.shared.reloadAllTimelines()
                if #available(iOS 18, *) { ControlCenter.shared.reloadAllControls() }
            }
            .onChange(of: macsSignature) { _, _ in
                WidgetCenter.shared.reloadAllTimelines()
            }
    }
}

/// The remote, opened out of the Mac's row on My Macs and put back into it.
///
/// One rounded card does all of it. Tapping a row grows the card from that row to the full screen;
/// the remote inside scales with it and comes into focus. Pulling the grabber down shrinks the card
/// and carries it with the finger; let go past the catch and it flies back into the row it came from.
/// Animatable on both values, so a spring on either replays the whole path frame by frame.
private struct RemoteStage: View, Animatable {
    var expand: CGFloat
    var pull: CGFloat
    let client: RemoteClient
    let idle: IdleManager
    @Binding var night: Bool
    let home: HomePull
    let screen: CGSize
    let topInset: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(expand, pull) }
        set { expand = newValue.first; pull = newValue.second }
    }

    @Environment(\.theme) private var theme

    var body: some View {
        let e = expand.clamped(to: 0...1)
        let rest = e > 0.999 && pull < 0.5
        let card = cardRect(e)
        let radius = cardRadius(e)
        let k = card.width / max(1, screen.width)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let remoteOpacity = ((e - 0.12) / 0.4).clamped(to: 0...1)
        let cardOpacity = (e / 0.12).clamped(to: 0...1)

        ZStack(alignment: .topLeading) {
            // Drawn on a clear layer so their full-screen sizes never stretch the remote's layout.
            Color.clear
                .overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        // My Macs dims a touch behind the card, tied to how far open it is.
                        Color.black
                            .opacity(0.18 * e * (1 - (pull / 400).clamped(to: 0...1)))
                            .frame(width: screen.width, height: screen.height)

                        // The card's own face, under the remote.
                        shape
                            .fill(theme.background)
                            .frame(width: card.width, height: card.height)
                            .shadow(color: .black.opacity(rest ? 0 : 0.18 * cardOpacity), radius: 22, y: 8)
                            .offset(x: card.minX, y: card.minY)
                            .opacity(cardOpacity)
                    }
                }
                .allowsHitTesting(false)

            RemoteScreen(client: client, idle: idle, night: $night, home: home)
                .padding(.top, topInset)
                .frame(width: screen.width)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(theme.background.ignoresSafeArea())
                .scaleEffect(rest ? 1 : k, anchor: .topLeading)
                .offset(x: rest ? 0 : card.minX, y: rest ? 0 : card.minY)
                .blur(radius: remoteOpacity < 1 ? (1 - remoteOpacity) * 8 : 0)
                .opacity(remoteOpacity)
                .mask(alignment: .topLeading) {
                    if rest {
                        Rectangle().ignoresSafeArea()
                    } else {
                        shape
                            .frame(width: card.width, height: card.height)
                            .offset(x: card.minX, y: card.minY)
                            .ignoresSafeArea()
                    }
                }
                .ignoresSafeArea(.container, edges: .top)
                .allowsHitTesting(home.isPresented && e > 0.98)
                .accessibilityHidden(!home.isPresented)
        }
    }

    /// Where the card is: between the row it came from (0) and wherever the finger holds it (1).
    private func cardRect(_ e: CGFloat) -> CGRect {
        let held = heldRect
        let o = home.origin(in: screen)
        return CGRect(
            x: o.minX + (held.minX - o.minX) * e,
            y: o.minY + (held.minY - o.minY) * e,
            width: o.width + (held.width - o.width) * e,
            height: o.height + (held.height - o.height) * e
        )
    }

    /// The full screen, shrunk and carried down by the pull.
    private var heldRect: CGRect {
        let scale = 1 - min(0.3, pull / screen.height * 0.55)
        let w = screen.width * scale, h = screen.height * scale
        return CGRect(x: (screen.width - w) / 2, y: pull, width: w, height: h)
    }

    private func cardRadius(_ e: CGFloat) -> CGFloat {
        // Square at rest (the screen rounds it), rounding as soon as it's pulled; the row's own corner at 0.
        let held = min(HomePull.screenRadius, pull * 1.2)
        return Radius.control + (held - Radius.control) * e
    }
}

/// Opening the remote and putting it back.
///
/// Tap a Mac's row: the remote grows out of that row. Pull the grabber down: it resists (0.45× the
/// finger) until the catch, clicks, then follows 1:1, shrinking as it goes. Let go past the catch, or
/// flick, and it flies back into the row; before it, it springs back up.
@MainActor
@Observable
final class HomePull {
    /// 0 = folded into its row, 1 = full screen. Springs; the stage redraws every frame.
    var expand: CGFloat = 0
    /// How far the finger has carried the remote down, in points.
    var pull: CGFloat = 0
    /// Where the remote is headed: up, or back in its row.
    private(set) var isPresented = false
    /// Pulled past the catch: letting go now puts the remote away.
    private(set) var armed = false

    /// Each Mac row's frame on screen, so the remote can come out of (and go back into) it.
    var rowFrames: [UUID: CGRect] = [:]
    /// The row the remote belongs to.
    var originID: UUID?

    var isVisible: Bool { expand > 0.001 }

    static let catchDistance: CGFloat = 90
    static let screenRadius: CGFloat = 55
    /// Opening from a tap: no bounce, nothing threw it.
    static let open = Animation.spring(duration: 0.5, bounce: 0)
    /// Putting it away after a pull: a little life, since the finger threw it.
    static let putAway = Animation.spring(duration: 0.48, bounce: 0.08)
    /// Not far enough: back up quickly.
    static let snapBack = Animation.spring(duration: 0.32, bounce: 0)

    func origin(in screen: CGSize) -> CGRect {
        if let id = originID, let frame = rowFrames[id] { return frame }
        return CGRect(x: 16, y: screen.height * 0.3, width: screen.width - 32, height: 70)
    }

    func present(animated: Bool = true) {
        guard !isPresented else { return }
        isPresented = true
        armed = false
        pull = 0
        if animated {
            Haptics.thunk()
            withAnimation(Self.open) { expand = 1 }
        } else {
            expand = 1
        }
    }

    /// Opens the remote out of this Mac's row.
    func present(from id: UUID) {
        originID = id
        present()
    }

    func dismiss() {
        guard isPresented else { return }
        isPresented = false
        armed = false
        Haptics.keyUp()
        withAnimation(Self.putAway) {
            expand = 0
        } completion: { [weak self] in
            guard let self, !self.isPresented else { return }
            self.pull = 0
        }
    }

    func goHome() { dismiss() }

    func pullChanged(_ translation: CGFloat) {
        guard isPresented else { return }
        let d = max(0, translation)
        let c = Self.catchDistance
        pull = d < c ? d * 0.45 : c * 0.45 + (d - c)
        let nowArmed = d >= c
        if nowArmed != armed {
            armed = nowArmed
            if nowArmed { Haptics.thunk() } else { Haptics.toggle() }
        }
    }

    func pullEnded(translation: CGFloat, predicted: CGFloat) {
        guard isPresented else { return }
        let flick = predicted - translation > 220 && translation > 20
        if armed || flick {
            dismiss()
        } else {
            armed = false
            withAnimation(Self.snapBack) { pull = 0 }
        }
    }
}

/// The moments Pro screens appear on their own:
/// - the first successful connection starts the trial and says so;
/// - the first time you're back on My Macs after the trial ran out, the paywall;
/// - early supporters get a thank-you, once.
/// Nothing ever pops up over the remote except the trial-started note, right after connecting.
private struct ProLifecycle: ViewModifier {
    let client: RemoteClient
    let inSession: Bool
    @Binding var night: Bool

    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro
    @AppStorage(ProFlags.trialEndedShown) private var trialEndedShown = false
    @AppStorage(ProFlags.earlySupporterThanked) private var earlySupporterThanked = false

    private enum Moment: Equatable { case loading, trialNotStarted, trial, free, paid, earlySupporter }

    private var moment: Moment {
        // A paying user looks free until the App Store answers: don't lock Night or show the paywall yet.
        if !store.entitlementsLoaded, store.access == .free { return .loading }
        return switch store.access {
        case .trialNotStarted: .trialNotStarted
        case .trial: .trial
        case .free: .free
        case .pro(.earlySupporter): .earlySupporter
        case .pro: .paid
        }
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: client.isConnected) { _, connected in
                guard connected, store.startTrialIfNeeded() else { return }
                Analytics.plan = store.access.analyticsName
                Analytics.capture(.trialStarted)
                Task {
                    // Let the remote's crossfade land first.
                    try? await Task.sleep(for: .milliseconds(700))
                    presentPro(.trialStarted)
                }
            }
            .onChange(of: moment, initial: true) { _, now in
                // Night mode is Pro: drop back to the day palette when it locks.
                if now == .free, night { night = false }
                if now != .loading { Analytics.plan = store.access.analyticsName }
                showPendingMoment()
            }
            .onChange(of: inSession) { _, _ in showPendingMoment() }
            .onChange(of: night) { _, on in
                // Not when it switches itself off as Pro ends.
                if store.isUnlocked { Analytics.capture(.nightModeChanged, ["on": on]) }
            }
    }

    private func showPendingMoment() {
        guard !inSession else { return }
        switch moment {
        case .free where !trialEndedShown:
            trialEndedShown = true
            presentAfterSettling(.paywall(.trialEnded), while: .free)
        case .earlySupporter where !earlySupporterThanked:
            earlySupporterThanked = true
            presentAfterSettling(.earlySupporter, while: .earlySupporter)
        default:
            break
        }
    }

    /// Shows the sheet after a beat, unless the moment changed meanwhile (a purchase restored late).
    private func presentAfterSettling(_ sheet: ProSheet, while expected: Moment) {
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard moment == expected else { return }
            presentPro(sheet)
        }
    }
}
