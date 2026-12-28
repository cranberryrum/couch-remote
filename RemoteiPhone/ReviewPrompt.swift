import StoreKit
import SwiftUI

/// Asks for an App Store rating at a calm moment: after a few sessions that actually worked, when you
/// have just come back to My Macs (never while you're using the trackpad). At most once per app
/// version, and iOS itself caps how often the prompt can appear.
private struct ReviewPrompt: ViewModifier {
    /// True while the remote screen is up.
    let inSession: Bool
    /// True when the session just ended with a problem (a dropped link, a refused connection).
    /// Never ask for a rating right after something went wrong.
    let endedWithProblem: Bool

    @Environment(\.requestReview) private var requestReview
    @AppStorage("review.goodSessions") private var goodSessions = 0
    @AppStorage("review.lastPromptedVersion") private var lastPromptedVersion = ""
    @State private var sessionStart: Date?

    private static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    func body(content: Content) -> some View {
        content.onChange(of: inSession, initial: true) { _, now in
            if now {
                sessionStart = Date()
                return
            }
            guard let start = sessionStart else { return }
            sessionStart = nil
            guard !endedWithProblem,
                  Date().timeIntervalSince(start) >= Tuning.reviewSessionMinimum else { return }
            goodSessions += 1
            guard goodSessions >= Tuning.reviewAfterGoodSessions,
                  lastPromptedVersion != Self.version else { return }
            lastPromptedVersion = Self.version
            Task {
                // Let the crossfade back to My Macs finish before the system sheet appears.
                try? await Task.sleep(for: .seconds(1))
                requestReview()
                Analytics.capture(.reviewPromptRequested, ["good_sessions": goodSessions])
            }
        }
    }
}

extension View {
    func reviewPrompt(inSession: Bool, endedWithProblem: Bool) -> some View {
        modifier(ReviewPrompt(inSession: inSession, endedWithProblem: endedWithProblem))
    }
}
