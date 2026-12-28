import RemoteKit
import SwiftUI
import UIKit

/// Type the 6-digit code shown under the Mac's QR code. For a phone whose camera is broken,
/// missing or switched off. It finishes on its own once the sixth digit goes in.
struct CodeEntryView: View {
    let client: RemoteClient
    /// Camera access was refused, so this is the only way in; say why we're here.
    var cameraOff = false
    /// The Mac to forget once the new one works.
    var replacing: UUID?
    let done: () -> Void

    @State private var digits = ""
    @State private var chosen: UUID?
    @State private var status = Status.typing
    @State private var shake = 0
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Status: Equatable {
        case typing
        case checking
        case problem(String)
    }

    /// Macs on this Wi-Fi that are showing a code right now.
    private var candidates: [NearbyMac] { client.nearbyMacs.filter(\.showingCode) }

    private var target: NearbyMac? {
        if let chosen, let mac = candidates.first(where: { $0.id == chosen }) { return mac }
        return candidates.count == 1 ? candidates.first : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if candidates.count > 1 { macPicker }
                boxes
                statusLine
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.never)
        .onAppear {
            focused = true
            Analytics.capture(.codeEntryOpened, ["camera_off": cameraOff])
        }
        .onChange(of: target?.id) { _, _ in submitIfReady() }
    }

    // MARK: Pieces

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Type the code from your Mac")
                .font(.title2.bold())
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var subtitle: String {
        if let target, !target.supportsCode {
            return "Update Couch Remote on \(target.name) to pair with a code. The QR code works with any version."
        }
        let lead = cameraOff ? "Camera access is off, so pair with the code instead. " : ""
        switch candidates.count {
        case 0:
            return lead + "On your Mac, click Couch Remote in the menu bar and choose Pair iPhone. The code is under the QR code."
        case 1:
            return lead + "It's under the QR code on \(candidates[0].name)."
        default:
            return lead + "Pick the Mac, then type the code under its QR code."
        }
    }

    private var macPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(candidates) { mac in
                    let selected = target?.id == mac.id
                    Button { chosen = mac.id } label: {
                        Label(mac.name, systemImage: "laptopcomputer")
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(.white.opacity(selected ? 0.22 : 0.08), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(selected ? 0.5 : 0), lineWidth: 1))
                    }
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    /// Six boxes over a hidden field, so the system number pad (and code autofill) do the typing.
    private var boxes: some View {
        ZStack {
            TextField("", text: $digits)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .disabled(status == .checking)
                .onChange(of: digits) { _, new in
                    let clean = String(new.filter { $0.isASCII && $0.isNumber }.prefix(PairingCode.digits))
                    if clean != new { digits = clean }
                    if case .problem = status, !clean.isEmpty { status = .typing }
                    // Typed, pasted or filled in by the system all land here.
                    if clean == new { submitIfReady() }
                }
                .accessibilityLabel("Pairing code")
                .accessibilityValue(digits.map(String.init).joined(separator: " "))

            HStack(spacing: 8) {
                ForEach(0..<PairingCode.digits, id: \.self) { index in
                    box(index)
                    if index == 2 { Spacer().frame(width: 6) }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .modifier(Shake(amount: CGFloat(shake)))
            .animation(.easeOut(duration: 0.35), value: shake)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    private func box(_ index: Int) -> some View {
        let characters = Array(digits)
        let filled = index < characters.count
        let isCursor = index == characters.count && focused && status != .checking
        return Text(filled ? String(characters[index]) : " ")
            .font(.system(size: 28, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(.white.opacity(filled ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(isCursor ? 0.55 : 0), lineWidth: 1.5)
            )
            .animation(Motion.quick, value: filled)
    }

    @ViewBuilder
    private var statusLine: some View {
        switch status {
        case .typing:
            EmptyView()
        case .checking:
            HStack(spacing: 10) {
                ProgressView().tint(.white)
                Text("Checking with \(target?.name ?? "your Mac")…")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .transition(.opacity)
        case .problem(let text):
            Label(text, systemImage: "exclamationmark.circle")
                .font(.subheadline)
                .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        }
    }

    // MARK: Submitting

    private func submitIfReady() {
        guard digits.count == PairingCode.digits, status != .checking,
              let target, target.supportsCode else { return }
        let code = digits
        let name = target.name
        status = .checking
        Task {
            let outcome = await client.pairWithCode(code, macID: target.id, replacing: replacing)
            Analytics.capture(.codeSubmitted, ["result": outcome.analyticsName])
            switch outcome {
            case .paired:
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                done()
            case .wrongCode:
                fail("That code didn't match. Your Mac now shows a new one: type that.")
            case .notShowing:
                fail("\(name) isn't showing a code any more. Start pairing on the Mac again.")
            case .lockedOut:
                fail("Too many wrong codes. On your Mac, cancel pairing and start it again.")
            case .busy:
                fail("Another iPhone is entering a code on \(name). Try again in a moment.")
            case .unreachable:
                fail("Couldn't reach \(name). Check that both are on the same Wi-Fi.")
            }
        }
    }

    private func fail(_ text: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        withAnimation(Motion.quick) { status = .problem(text) }
        if !reduceMotion { shake += 1 }
        digits = ""
        focused = true
    }
}

/// A short side-to-side shake for a wrong code.
private struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(amount * .pi * 4), y: 0))
    }
}
