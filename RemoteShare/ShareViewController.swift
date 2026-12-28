import RemoteKit
import SwiftUI
import UIKit

/// "Couch Remote" in the share sheet: a web link opens on the Mac used last; text goes to its
/// clipboard. The sheet shows how it went and closes itself.
final class ShareViewController: UIViewController {
    private let status = ShareStatus()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareStatusView(status: status))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Task { await send() }
    }

    private func send() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        do {
            if let url = await firstWebURL(in: providers) {
                status.state = .sending("Opening link on")
                let mac: PairedMac
                if url.absoluteString.utf8.count <= Message.maxURLBytes {
                    mac = try await Analytics.quickAction("open_link", from: "share_sheet") {
                        try await MacLink.send([.openURL(url.absoluteString)], to: nil, needsActions: true)
                    }
                    status.state = .done("Opened on \(mac.displayName)")
                } else {
                    mac = try await copy(url.absoluteString, as: "copy_long_link")
                    status.state = .done("Too long to open; copied to \(mac.displayName)")
                }
            } else if let text = await firstText(in: providers), !text.isEmpty {
                status.state = .sending("Copying to")
                let mac = try await copy(text, as: "copy_text")
                status.state = .done("Copied to \(mac.displayName)")
            } else {
                status.state = .failed("There's no link or text to send.")
                Analytics.capture(.quickActionUsed, ["action": "none", "source": "share_sheet", "result": "nothing_to_send"])
            }
        } catch {
            status.state = .failed(error.localizedDescription)
        }
        try? await Task.sleep(for: .seconds(status.state.isDone ? 1 : 3))
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func copy(_ text: String, as action: String) async throws -> PairedMac {
        try await Analytics.quickAction(action, from: "share_sheet") {
            guard let messages = Message.clipboardMessages(for: text, transferID: .random(in: .min ... .max)) else {
                throw MacLinkError.tooLong
            }
            return try await MacLink.send(messages, to: nil, needsActions: true)
        }
    }

    private func firstWebURL(in providers: [NSItemProvider]) async -> URL? {
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            if let url = await load(URL.self, from: provider),
               let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) {
                return url
            }
        }
        return nil
    }

    private func load<T: Transferable & Sendable>(_ type: T.Type, from provider: NSItemProvider) async -> T? {
        await withCheckedContinuation { continuation in
            _ = provider.loadTransferable(type: type) { continuation.resume(returning: try? $0.get()) }
        }
    }

    private func firstText(in providers: [NSItemProvider]) async -> String? {
        for provider in providers where provider.canLoadObject(ofClass: String.self) {
            if let text = await load(String.self, from: provider) { return text }
        }
        return nil
    }
}

@Observable
final class ShareStatus {
    enum State {
        case starting
        case sending(String)
        case done(String)
        case failed(String)

        var isDone: Bool {
            if case .done = self { return true }
            return false
        }
    }

    var state: State = .starting
}

struct ShareStatusView: View {
    let status: ShareStatus

    var body: some View {
        VStack(spacing: 14) {
            switch status.state {
            case .starting, .sending:
                ProgressView()
                    .controlSize(.large)
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.green)
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.orange)
            }
            Text(message)
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .animation(.default, value: message)
    }

    private var message: String {
        switch status.state {
        case .starting: "Couch Remote"
        case .sending(let verb): "\(verb) your Mac…"
        case .done(let text), .failed(let text): text
        }
    }
}
