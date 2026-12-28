import RemoteKit
import SwiftUI
import UIKit

/// "Request a feature", from the About sheet. The idea goes privately to the developer through
/// the app's iCloud (CloudKit) database. Without iCloud, it falls back to a pre-filled GitHub issue.
struct FeatureRequestView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var idea = ""
    @State private var email = ""
    @State private var availability = FeatureRequests.Availability.checking
    @State private var status = Status.editing
    @FocusState private var field: Field?

    private enum Field { case idea, email }

    private enum Status: Equatable {
        case editing
        case sending
        case sent
        case failed(String)
    }

    private static let issues = URL(string: "https://github.com/cranberryrum/couch-remote/issues")!

    private var trimmed: String { idea.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var emailOK: Bool { trimmedEmail.isEmpty || FeatureRequests.looksLikeEmail(trimmedEmail) }
    private var tooLong: Bool { idea.count > FeatureRequests.maxLength }
    private var canSend: Bool { !trimmed.isEmpty && !tooLong && emailOK && status != .sending }

    var body: some View {
        ZStack {
            if status == .sent {
                sentView
                    .transition(.opacity)
            } else {
                form
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.easeOut(0.25), value: status == .sent)
        .background(theme.sheetBackground)
        // A stray swipe shouldn't throw away a half-written idea.
        .interactiveDismissDisabled(!trimmed.isEmpty && status != .sent)
        .onChange(of: idea) { _, _ in clearError() }
        .onChange(of: email) { _, _ in clearError() }
        .task {
            availability = await FeatureRequests.availability()
        }
        .task {
            // After the sheet has risen: focusing mid-animation is ignored.
            try? await Task.sleep(for: .milliseconds(450))
            field = .idea
        }
    }

    // MARK: Writing

    private var form: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Request a feature")
                            .font(.title2.bold())
                            .foregroundStyle(theme.foreground)
                        Text("What would make Couch Remote better for you? I read every one.")
                            .font(.subheadline)
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 4)

                    Shelf(title: "Your idea", trailing: {
                        // Only once it matters, so the empty form stays quiet.
                        if idea.count > FeatureRequests.maxLength - 200 {
                            Text("\(idea.count) / \(FeatureRequests.maxLength)")
                                .font(Faces.label(10.5))
                                .foregroundStyle(tooLong ? Color.red : theme.secondary)
                        }
                    }) {
                        Card {
                            ZStack(alignment: .topLeading) {
                                if idea.isEmpty {
                                    Text("For example: a button to skip intros")
                                        .foregroundStyle(theme.secondary.opacity(0.7))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 8)
                                        .allowsHitTesting(false)
                                }
                                TextEditor(text: $idea)
                                    .focused($field, equals: .idea)
                                    .scrollContentBackground(.hidden)
                                    .foregroundStyle(theme.foreground)
                                    .frame(minHeight: 140)
                                    .accessibilityLabel("Your idea")
                            }
                            .font(.body)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                        }
                    }

                    if availability != .noAccount {
                        Shelf("Your email · optional") {
                            Card {
                                TextField("Only if you'd like a reply", text: $email)
                                    .focused($field, equals: .email)
                                    .keyboardType(.emailAddress)
                                    .textContentType(.emailAddress)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .submitLabel(.send)
                                    .onSubmit(send)
                                    .foregroundStyle(theme.foreground)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 14)
                            }
                        }
                    }

                    note
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)

            bottomButton
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private var note: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if case .failed(let message) = status {
                    Label(message, systemImage: "exclamationmark.circle")
                        .foregroundStyle(Color.red)
                } else if !emailOK {
                    Label("That email doesn't look right. Leave it empty if you don't want a reply.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(Color.red)
                } else if availability == .noAccount {
                    Text("Sign in to iCloud in Settings to send this straight to me, or post it on GitHub. Posting there needs a free GitHub account, and ideas there are public.")
                        .foregroundStyle(theme.secondary)
                } else {
                    Text("Sent privately to me through Apple's iCloud, with the app and iOS version. Nobody else can read it, and your email is only used to write back.")
                        .foregroundStyle(theme.secondary)
                }
            }
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 18) {
                if availability != .noAccount {
                    Button("Post on GitHub instead", action: openGitHub)
                        .disabled(trimmed.isEmpty)
                }
                Link("Or message me on X", destination: Creator.twitter)
            }
            .font(Faces.label(10))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(theme.secondary)
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var bottomButton: some View {
        if availability == .noAccount {
            Button(action: openGitHub) {
                Label("Continue on GitHub", systemImage: "arrow.up.right")
            }
            .buttonStyle(ProButtonStyle())
            .disabled(trimmed.isEmpty)
            .opacity(trimmed.isEmpty ? 0.5 : 1)
        } else {
            Button(action: send) {
                HStack(spacing: 10) {
                    if status == .sending {
                        ProgressView().tint(.white)
                    }
                    Text(status == .sending ? "Sending…" : "Send")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(ProButtonStyle())
            .disabled(!canSend)
            .opacity(canSend || status == .sending ? 1 : 0.5)
        }
    }

    // MARK: Sent

    private var sentView: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 14) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(.white, Color(red: 0.2, green: 0.66, blue: 0.36))
                    .accessibilityHidden(true)
                Text("Thanks, got it")
                    .font(.title2.bold())
                    .foregroundStyle(theme.foreground)
                Text(trimmedEmail.isEmpty
                     ? "Your idea is with me. I read every one."
                     : "Your idea is with me. I read every one, and I'll write back to \(trimmedEmail).")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 32)
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(ProButtonStyle())
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
    }

    // MARK: Actions

    private func send() {
        guard canSend else { return }
        if let wait = FeatureRequests.waitRemaining() {
            status = .failed("You just sent one. Try again in \(Int(wait.rounded(.up))) seconds.")
            return
        }
        field = nil
        status = .sending
        let idea = trimmed
        let email = trimmedEmail
        Task {
            do {
                try await FeatureRequests.send(idea: idea, email: email.isEmpty ? nil : email)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                status = .sent
                Analytics.capture(.featureRequested, ["result": "ok"])
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                status = .failed(FeatureRequests.message(for: error))
                Analytics.capture(.featureRequested, ["result": "failed"])
            }
        }
    }

    private func clearError() {
        if case .failed = status { status = .editing }
    }

    private func openGitHub() {
        if let url = issueURL() { openURL(url) }
        Analytics.capture(.featureRequested, ["result": "github"])
        dismiss()
    }

    /// A new-issue link with the title and body filled in.
    private func issueURL() -> URL? {
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        let title = "Feature request: " + (firstLine.count > 70 ? String(firstLine.prefix(70)) + "…" : firstLine)
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let body = """
        \(trimmed)

        ---
        Couch Remote \(version) · iOS \(UIDevice.current.systemVersion)
        """
        var components = URLComponents(url: Self.issues.appending(path: "new"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "body", value: body),
        ]
        return components?.url
    }
}
