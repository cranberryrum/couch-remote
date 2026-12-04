import RemoteKit
import SwiftUI
import UIKit

/// "Request a feature", from the About sheet. There's no server, so the idea goes out as a
/// pre-filled GitHub issue the person reviews and posts themselves.
struct FeatureRequestView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var idea = ""
    @FocusState private var focused: Bool

    private static let issues = URL(string: "https://github.com/cranberryrum/couch-remote/issues")!

    private var trimmed: String { idea.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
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

                    Shelf("Your idea") {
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
                                    .focused($focused)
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

                    Text("This opens GitHub with your idea filled in, plus the app and iOS version. You can edit it there before posting. Posting needs a free GitHub account, and ideas there are public.")
                        .font(.footnote)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)

                    HStack(spacing: 18) {
                        Link("See other ideas", destination: Self.issues)
                        Link("Or message me on X", destination: Creator.twitter)
                    }
                    .font(Faces.label(10))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.secondary)
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)

            Button {
                if let url = issueURL() { openURL(url) }
                dismiss()
            } label: {
                Label("Continue on GitHub", systemImage: "arrow.up.right")
            }
            .buttonStyle(ProButtonStyle())
            .disabled(trimmed.isEmpty)
            .opacity(trimmed.isEmpty ? 0.5 : 1)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(theme.sheetBackground)
        .task {
            // After the sheet has risen: focusing mid-animation is ignored.
            try? await Task.sleep(for: .milliseconds(450))
            focused = true
        }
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
