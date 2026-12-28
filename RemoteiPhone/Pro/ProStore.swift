import Foundation
import RemoteKit
import StoreKit
import SwiftUI

/// Who gets Pro, and why.
///
/// - Everyone starts with a 7-day free trial of everything. The clock starts on the first
///   successful connection to a Mac (so setup time doesn't eat into it), and the start date lives
///   in the Keychain, so deleting and reinstalling the app doesn't reset it.
/// - After the trial: Free (trackpad, keyboard, the media row, one Mac), or Pro: one small
///   one-time purchase, yours for good. No subscriptions.
/// - People who installed the app while it was free keep Pro, for free, for good.
enum Access: Equatable {
    /// Before the first connection. Everything is unlocked; the trial hasn't started yet.
    case trialNotStarted
    case trial(endsAt: Date)
    /// Trial over, nothing bought.
    case free
    case pro(ProSource)

    var isUnlocked: Bool {
        if case .free = self { return false }
        return true
    }

    var isPaidOrGifted: Bool {
        if case .pro = self { return true }
        return false
    }
}

enum ProSource: String, CaseIterable, Identifiable {
    /// Bought Pro (the one-time purchase).
    case lifetime
    /// Installed the app back when it was free.
    case earlySupporter

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lifetime: "Bought"
        case .earlySupporter: "Early supporter"
        }
    }
}

/// What you can buy: Pro, once. The ID must match App Store Connect (and StoreKit/CouchRemote.storekit).
/// It keeps the `.lifetime` product ID, which was set up first.
enum Plan: String, CaseIterable, Identifiable {
    case lifetime

    var id: String { rawValue }

    var productID: String { "com.adityakolte.couchremote.ios.pro.lifetime" }

    var source: ProSource { .lifetime }

    var title: String { "Pro" }

    #if DEBUG
    /// Shown only in builds run from Xcode while the App Store hasn't answered (e.g. a simulator launched
    /// without the StoreKit configuration). Real users always see the App Store's own prices.
    var placeholderPrice: String { "$9.99" }
    #endif

    init?(productID: String) {
        guard let plan = Plan.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = plan
    }
}

@Observable
final class ProStore {
    /// The first iPhone build (CFBundleVersion) that has the trial and paywall. Anyone whose
    /// original download is older than this installed a free app and keeps Pro.
    static let firstPaidBuild = 13
    static let trialLength: TimeInterval = 7 * 24 * 60 * 60

    // MARK: State

    private(set) var products: [Plan: Product] = [:]
    private(set) var productsFailed = false
    /// Plans with a live entitlement from the App Store.
    private(set) var purchased: Set<Plan> = []
    /// False until the App Store has answered once this launch. Until then `purchased` holds only
    /// what was cached last time, so a `.free` answer may be wrong and nothing should act on it.
    private(set) var entitlementsLoaded = false
    private(set) var trialStartedAt: Date?
    private(set) var isEarlySupporter = false
    private(set) var purchaseInFlight: Plan?
    var purchaseError: String?
    /// Advances every minute so trial countdowns and expiry update on screen.
    private(set) var now = Date()

    // Compiled into builds run from Xcode only: TestFlight and App Review both run Release builds
    // against the sandbox, and neither may contain the debug panel or the pretend purchase.
    #if DEBUG
    /// Pretend to own a plan. Stored, so it survives relaunches while testing.
    var debugOwned: ProSource? {
        didSet { defaults.set(debugOwned?.rawValue, forKey: Keys.debugOwned) }
    }
    /// Facts about the install, shown in the debug panel.
    private(set) var originalBuild: String?
    private(set) var storeEnvironment: String?
    #endif

    var access: Access {
        #if DEBUG
        if let debugOwned { return .pro(debugOwned) }
        #endif
        if isEarlySupporter { return .pro(.earlySupporter) }
        if purchased.contains(.lifetime) { return .pro(.lifetime) }
        guard let trialStartedAt else { return .trialNotStarted }
        let end = trialStartedAt.addingTimeInterval(Self.trialLength)
        return end > now ? .trial(endsAt: end) : .free
    }

    var isUnlocked: Bool { access.isUnlocked }

    /// Free plan: the one Mac that stays usable. Defaults to the first paired Mac.
    var freeMacID: UUID? {
        didSet { defaults.set(freeMacID?.uuidString, forKey: Keys.freeMac) }
    }

    func freeMac(among macs: [PairedMac]) -> UUID? {
        if let freeMacID, macs.contains(where: { $0.macID == freeMacID }) { return freeMacID }
        return macs.first?.macID
    }

    /// Free plan with a Mac already paired: the one a new Mac would replace. Nil when there's room.
    func macToReplace(among macs: [PairedMac]) -> PairedMac? {
        guard !isUnlocked, let id = freeMac(among: macs) else { return nil }
        return macs.first { $0.macID == id }
    }

    /// True when this Mac can't be used on the free plan.
    func isLocked(_ macID: UUID, among macs: [PairedMac]) -> Bool {
        !isUnlocked && freeMac(among: macs) != macID
    }

    /// Whole days left in the trial, counting today: 7 on the first day, 1 on the last.
    var trialDaysLeft: Int? {
        guard case .trial(let end) = access else { return nil }
        return max(1, Int((end.timeIntervalSince(now) / 86_400).rounded(.up)))
    }

    // MARK: Plumbing

    @ObservationIgnored private let secrets: SecretStore
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var tickTask: Task<Void, Never>?

    private enum Keys {
        static let trialStart = "pro.trialStart"
        static let earlySupporter = "pro.earlySupporter"
        static let evaluated = "pro.evaluated"
        #if DEBUG
        static let debugOwned = "pro.debugOwned"
        #endif
        static let freeMac = "pro.freeMac"
        static let awaitingApproval = "analytics.purchasePending"
        /// The last plans the App Store confirmed, so Pro holds from the first frame of a launch.
        static let owned = "pro.owned"
    }

    /// `hadPairedMacs`: whether this install already had Macs paired the first time a Pro build
    /// ran. That only happens for people who used the free version, so it marks them as early
    /// supporters even when the App Store can't be asked (offline, TestFlight).
    init(hadPairedMacs: Bool, secrets: SecretStore = KeychainSecretStore(service: "com.adityakolte.couchremote.ios")) {
        self.secrets = secrets
        if let data = secrets.read(Keys.trialStart),
           let seconds = Double(String(decoding: data, as: UTF8.self)) {
            trialStartedAt = Date(timeIntervalSince1970: seconds)
        }
        isEarlySupporter = secrets.read(Keys.earlySupporter) != nil
        if let data = secrets.read(Keys.owned) {
            purchased = Set(String(decoding: data, as: UTF8.self).split(separator: ",").compactMap { Plan(rawValue: String($0)) })
        }
        if secrets.read(Keys.evaluated) == nil {
            if hadPairedMacs && trialStartedAt == nil { markEarlySupporter() }
            try? secrets.write(Data("1".utf8), account: Keys.evaluated)
        }
        #if DEBUG
        if let raw = defaults.string(forKey: Keys.debugOwned) {
            debugOwned = ProSource(rawValue: raw)
        }
        #endif
        freeMacID = defaults.string(forKey: Keys.freeMac).flatMap(UUID.init(uuidString:))

        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    if transaction.revocationDate != nil {
                        Analytics.capture(.purchaseRefunded)
                    } else if self.defaults.bool(forKey: Keys.awaitingApproval) {
                        // A purchase that was waiting for a parent or the bank went through.
                        self.defaults.removeObject(forKey: Keys.awaitingApproval)
                        Analytics.capture(.purchaseCompleted, ["was_pending": true])
                    }
                }
                await self.refreshEntitlements()
            }
        }
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                self?.now = Date()
            }
        }
        // Prices load on their own: the original-download check can stall on a fresh install
        // (it talks to the App Store and may wait on the account), and the paywall needs a price.
        Task { await loadProducts() }
        // Entitlements first: they're read locally and answer fast, and the original-download
        // check can stall. Until they're in, a paying user would look free.
        Task {
            await refreshEntitlements()
            await checkOriginalPurchase()
        }
    }

    // MARK: Trial

    /// Called on every successful connection; only the first one starts the clock.
    func startTrialIfNeeded() -> Bool {
        guard trialStartedAt == nil, !access.isPaidOrGifted else { return false }
        setTrialStart(Date())
        return true
    }

    private func setTrialStart(_ date: Date?) {
        trialStartedAt = date
        now = Date()
        if let date {
            try? secrets.write(Data(String(date.timeIntervalSince1970).utf8), account: Keys.trialStart)
        } else {
            secrets.delete(Keys.trialStart)
        }
    }

    private func markEarlySupporter() {
        isEarlySupporter = true
        try? secrets.write(Data("1".utf8), account: Keys.earlySupporter)
    }

    // MARK: App Store

    func refresh() {
        now = Date()
        Task {
            await refreshEntitlements()
            if products.isEmpty { await loadProducts() }
        }
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: Plan.allCases.map(\.productID))
            var byPlan: [Plan: Product] = [:]
            for product in loaded {
                if let plan = Plan(productID: product.id) { byPlan[plan] = product }
            }
            products = byPlan
            productsFailed = byPlan.isEmpty
        } catch {
            productsFailed = true
        }
    }

    func refreshEntitlements() async {
        var owned: Set<Plan> = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil,
                  let plan = Plan(productID: transaction.productID) else { continue }
            if let expiry = transaction.expirationDate, expiry < Date() { continue }
            owned.insert(plan)
        }
        purchased = owned
        entitlementsLoaded = true
        if owned.isEmpty {
            secrets.delete(Keys.owned)
        } else {
            try? secrets.write(Data(owned.map(\.rawValue).sorted().joined(separator: ",").utf8), account: Keys.owned)
        }
    }

    /// The App Store records which build this Apple ID first downloaded. Before the paywall
    /// existed, the app was free, so those people keep Pro.
    private func checkOriginalPurchase() async {
        guard let result = try? await AppTransaction.shared,
              case .verified(let transaction) = result else { return }
        #if DEBUG
        originalBuild = transaction.originalAppVersion
        storeEnvironment = transaction.environment.rawValue
        #endif
        // Only trust the build number in production: Xcode and TestFlight always report "1.0".
        guard transaction.environment == .production,
              let build = Int(transaction.originalAppVersion),
              build < Self.firstPaidBuild else { return }
        markEarlySupporter()
    }

    func price(_ plan: Plan) -> String? {
        if let product = products[plan] { return product.displayPrice }
        #if DEBUG
        return plan.placeholderPrice
        #else
        return nil
        #endif
    }

    /// What people read before the trial starts (App Review guideline 3.1.1): how long it lasts,
    /// what needs Pro afterwards, and what it costs. The paywall behind it lists both sides.
    var trialNotice: String {
        let purchase = price(.lifetime).map { "a one-time \($0) purchase" } ?? "a one-time purchase"
        return "Everything is free for 7 days from your first connection. After that, Pro features need \(purchase)."
    }

    @discardableResult
    func purchase(_ plan: Plan, from context: PaywallContext) async -> Bool {
        var details = context.analytics
        func failed(_ reason: String) {
            details["reason"] = reason
            Analytics.capture(.purchaseFailed, details)
        }
        if products[plan] == nil { await loadProducts() }
        guard let product = products[plan] else {
            failed("store_not_reachable")
            purchaseError = "The App Store didn't answer. Check your connection and try again."
            return false
        }
        details["price"] = NSDecimalNumber(decimal: product.price).doubleValue
        details["currency"] = product.priceFormatStyle.currencyCode
        Analytics.capture(.purchaseStarted, details)
        purchaseInFlight = plan
        defer { purchaseInFlight = nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                Analytics.capture(.purchaseCompleted, details)
                await refreshEntitlements()
                return true
            case .success(.unverified):
                purchaseError = "The App Store couldn't verify that purchase."
                failed("unverified")
            case .pending:
                purchaseError = "Your purchase is waiting for approval. Pro unlocks as soon as it goes through."
                defaults.set(true, forKey: Keys.awaitingApproval)
                failed("pending")
            case .userCancelled:
                failed("cancelled")
            @unknown default:
                break
            }
        } catch {
            purchaseError = error.localizedDescription
            failed("error")
        }
        return false
    }

    /// Returns true if restoring turned up something.
    func restore() async -> Bool {
        try? await AppStore.sync()
        await refreshEntitlements()
        await checkOriginalPurchase()
        Analytics.capture(.purchasesRestored, ["found": access.isPaidOrGifted])
        if access.isPaidOrGifted { return true }
        purchaseError = "No purchases found for this Apple Account."
        return false
    }

    #if DEBUG
    // MARK: Debug (test builds)

    enum DebugTrial: String, CaseIterable, Identifiable {
        case notStarted = "Not started"
        case firstDay = "Day 1 (7 left)"
        case midway = "Day 5 (3 left)"
        case lastDay = "Last day"
        case expired = "Expired"
        var id: String { rawValue }
    }

    func debugSetTrial(_ state: DebugTrial) {
        let day: TimeInterval = 86_400
        switch state {
        case .notStarted: setTrialStart(nil)
        case .firstDay: setTrialStart(Date().addingTimeInterval(-60))
        case .midway: setTrialStart(Date().addingTimeInterval(-4 * day - 60))
        case .lastDay: setTrialStart(Date().addingTimeInterval(-6 * day - 3600))
        case .expired: setTrialStart(Date().addingTimeInterval(-8 * day))
        }
    }

    func debugSetEarlySupporter(_ on: Bool) {
        if on { markEarlySupporter() } else {
            isEarlySupporter = false
            secrets.delete(Keys.earlySupporter)
        }
    }
    #endif
}
