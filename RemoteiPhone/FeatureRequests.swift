import CloudKit
import UIKit

/// Sends "Request a feature" ideas to the app's public CloudKit database, so they land with the
/// developer without a server of our own. Nothing is sent until the person taps Send.
///
/// The record type is locked down in the CloudKit Console: signed-in iCloud users may create
/// records, nobody but the developer may read them (setup steps: appstore-screenshots/LISTING.md › Feature requests in CloudKit).
enum FeatureRequests {
    static let containerID = "iCloud.com.adityakolte.couchremote.ios"
    static let recordType = "FeatureRequest"
    static let maxLength = 1_000
    /// One idea a minute per phone, to keep a stuck finger or a script from flooding the inbox.
    static let cooldown: TimeInterval = 60

    private static let lastSentKey = "featureRequest.lastSent"
    private static var container: CKContainer { CKContainer(identifier: containerID) }

    enum Availability: Equatable {
        case checking
        case ready
        /// Not signed in to iCloud (or iCloud is restricted): offer GitHub instead.
        case noAccount
    }

    static func availability() async -> Availability {
        #if DEBUG
        // Lets the Send layout be checked on a simulator that isn't signed in to iCloud.
        if ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_ICLOUD_READY"] == "1" { return .ready }
        #endif
        do {
            switch try await container.accountStatus() {
            case .available: return .ready
            case .noAccount, .restricted: return .noAccount
            // Couldn't tell right now: let them try; a failed send explains itself.
            default: return .ready
            }
        } catch {
            return .ready
        }
    }

    /// Seconds until another idea can be sent, or nil if it can go now.
    static func waitRemaining(now: Date = Date()) -> TimeInterval? {
        let last = UserDefaults.standard.double(forKey: lastSentKey)
        guard last > 0 else { return nil }
        let left = cooldown - now.timeIntervalSince1970 + last
        return left > 0 ? left : nil
    }

    /// A light check: it's only used to write back, so typos are the reader's problem.
    static func looksLikeEmail(_ text: String) -> Bool {
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".")
            && !text.contains(where: \.isWhitespace)
    }

    static func send(idea: String, email: String?) async throws {
        let record = CKRecord(recordType: recordType)
        record["idea"] = String(idea.prefix(maxLength))
        if let email, !email.isEmpty { record["email"] = String(email.prefix(200)) }
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        record["appVersion"] = "\(version) (\(build))"
        record["iosVersion"] = UIDevice.current.systemVersion
        _ = try await container.publicCloudDatabase.save(record)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastSentKey)
    }

    /// What to tell the person when a send fails.
    static func message(for error: Error) -> String {
        let text = friendlyMessage(for: error)
        #if DEBUG
        // Test builds show the real cause, to tell a setup problem from a network one.
        let ns = error as NSError
        return text + "\n[\(ns.domain) \(ns.code): \(ns.localizedDescription)]"
        #else
        return text
        #endif
    }

    private static func friendlyMessage(for error: Error) -> String {
        guard let error = error as? CKError else {
            return "Couldn't send it. Try again in a moment."
        }
        switch error.code {
        case .networkUnavailable, .networkFailure, .serviceUnavailable:
            return "Couldn't reach iCloud. Check your connection and try again."
        case .notAuthenticated:
            return "Sign in to iCloud in Settings to send from here, or post it on GitHub."
        case .requestRateLimited, .zoneBusy, .quotaExceeded:
            return "iCloud is busy right now. Try again in a minute."
        default:
            return "Couldn't send it. Try again in a moment."
        }
    }
}
