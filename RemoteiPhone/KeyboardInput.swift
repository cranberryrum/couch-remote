import RemoteKit
import SwiftUI
import UIKit

/// A thin text strip above the system keyboard whose contents are mirrored to the Mac.
///
/// It's a real `UITextField` (not a bare `UIKeyInput` view) so the keyboard's own mic /
/// dictation, autocorrect and predictive text all work. Every edit is diffed against the previous
/// text: the removed tail becomes backspaces and the inserted tail becomes `text`, so an
/// autocorrect or dictation revision rewrites the Mac's text correctly instead of appending.
struct KeyboardInputView: UIViewRepresentable {
    let client: RemoteClient
    @Binding var isActive: Bool
    let onActivity: () -> Void

    @Environment(\.theme) private var theme

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> KeyboardField {
        let coordinator = context.coordinator
        let binding = $isActive
        coordinator.send = { [client] in client.send($0, evenIfLate: true) }
        coordinator.isAnswering = { [client] in client.isAnswering }
        coordinator.macKnows = { [client] in client.macKnows($0) }
        coordinator.onActivity = onActivity
        coordinator.onDone = { binding.wrappedValue = false }

        let field = KeyboardField()
        field.apply(theme)
        coordinator.clickObserver = NotificationCenter.default.addObserver(
            forName: .remoteClickSent, object: nil, queue: .main
        ) { [weak coordinator] _ in
            MainActor.assumeIsolated { coordinator?.commit() }
        }
        field.delegate = coordinator
        field.addTarget(coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        field.onEmptyBackspace = { [weak coordinator] in coordinator?.emit(.backspace) }
        field.inputAccessoryView = coordinator.makeAccessoryBar()
        coordinator.field = field

        // Becoming first responder must wait until the view is in a window.
        Task { field.becomeFirstResponder() }
        return field
    }

    func updateUIView(_ field: KeyboardField, context: Context) {
        context.coordinator.onActivity = onActivity
        field.apply(theme)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var send: (Message) -> Void = { _ in }
        var isAnswering: () -> Bool = { true }
        var macKnows: (KeyCode) -> Bool = { _ in true }
        var onActivity: () -> Void = {}
        var onDone: () -> Void = {}
        weak var field: KeyboardField?
        nonisolated(unsafe) var clickObserver: NSObjectProtocol?

        deinit {
            if let clickObserver { NotificationCenter.default.removeObserver(clickObserver) }
        }

        private var accessory: AccessoryBar?
        private var previous = ""
        private var commandLatched = false {
            didSet { accessory?.setCommandLatched(commandLatched) }
        }

        /// The keys ⌘ works with.
        private static let shortcutKeys: [Character: KeyCode] = [
            "a": .a, "b": .b, "c": .c, "d": .d, "e": .e, "f": .f, "g": .g, "h": .h, "i": .i, "j": .j, "k": .k,
            "l": .l, "m": .m, "n": .n, "o": .o, "p": .p, "q": .q, "r": .r, "s": .s, "t": .t, "u": .u, "v": .v,
            "w": .w, "x": .x, "y": .y, "z": .z, "=": .equal, "+": .equal, "-": .minus, "0": .zero, " ": .space,
        ]

        func makeAccessoryBar() -> AccessoryBar {
            let bar = AccessoryBar(
                onKey: { [weak self] in self?.emit($0) },
                onCommand: { [weak self] in
                    guard let self else { return }
                    // Or the shortcut's key could autocorrect the word before it, and count as text.
                    commit()
                    commandLatched.toggle()
                },
                onDone: { [weak self] in self?.field?.resignFirstResponder() }
            )
            accessory = bar
            return bar
        }

        /// Forgets the typed text without touching the Mac. Edits are mirrored as backspaces and
        /// new text at the Mac's caret, which is only right while the caret sits at the end of what
        /// was typed here; after an arrow key, Tab or a click it doesn't, and a later autocorrect
        /// would delete and retype the wrong characters.
        func commit() {
            guard !previous.isEmpty || !(field?.text ?? "").isEmpty else { return }
            // Ignore a pending autocorrect or dictation: there's no text to rewrite any more.
            field?.unmarkText()
            field?.text = ""
            previous = ""
            // Or the keyboard goes on suggesting words that start with what was just cleared. Next
            // turn: it isn't listening while it's still inserting the key that led here.
            Task { [weak field] in
                guard let field else { return }
                field.inputDelegate?.textWillChange(field)
                field.inputDelegate?.textDidChange(field)
            }
        }

        /// While the Mac isn't answering, nothing typed is sent: it would be lost, or land late and
        /// perhaps in another field. The strip says so instead of looking as if it worked.
        private func refuseIfNotConnected() -> Bool {
            guard !isAnswering() else { return false }
            commit()
            commandLatched = false
            field?.say(notConnectedEcho)
            return true
        }

        /// A special key, with ⌘ applied once if it is latched.
        func emit(_ key: KeyCode) {
            onActivity()
            if refuseIfNotConnected() { return }
            // Backspace on an empty field keeps working at the caret; anything else may move it.
            if key != .backspace { commit() }
            let modifiers: KeyModifiers = commandLatched ? .command : []
            commandLatched = false
            send(.key(key, modifiers: modifiers))
        }

        /// ⌘ with a typed character. It can change the Mac's text or caret, so what was typed here is
        /// forgotten. One that can't be sent says so rather than waiting for the next letter.
        private func shortcut(_ typed: Character) {
            commit()
            guard let key = Self.shortcutKeys[Character(typed.lowercased())] else {
                commandLatched = false
                field?.say("⌘ DOESN'T WORK WITH \(typed)")
                return
            }
            guard macKnows(key) else {
                commandLatched = false
                field?.say("UPDATE THE MAC APP FOR ⌘\(typed.uppercased())")
                return
            }
            emit(key)
        }

        @objc func editingChanged(_ field: UITextField) {
            onActivity()
            let new = field.text ?? ""
            let old = previous
            guard new != old else { return }
            if refuseIfNotConnected() { return }

            // ⌘ + a key is a shortcut, not text.
            if commandLatched {
                if new.count == old.count + 1, new.hasPrefix(old), let typed = new.last {
                    return shortcut(typed)
                }
                if new.count == old.count - 1, old.hasPrefix(new) {
                    commit()
                    return emit(.backspace)
                }
                commandLatched = false // a whole word or dictation: that's text
            }

            let oldCharacters = Array(old)
            let newCharacters = Array(new)
            var common = 0
            while common < min(oldCharacters.count, newCharacters.count),
                  oldCharacters[common] == newCharacters[common] {
                common += 1
            }
            for _ in 0..<(oldCharacters.count - common) { send(.key(.backspace)) }
            for message in Message.textMessages(for: String(newCharacters[common...])) { send(message) }
            previous = new
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            emit(.return)
            return false // keep the keyboard up
        }

        /// Keep the caret at the end: edits are mirrored as "append / delete from the end".
        func textFieldDidChangeSelection(_ field: UITextField) {
            guard field.markedTextRange == nil,
                  let selected = field.selectedTextRange,
                  selected.start != field.endOfDocument || selected.end != field.endOfDocument
            else { return }
            field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
        }

        func textFieldDidEndEditing(_ field: UITextField) {
            field.text = ""
            previous = ""
            commandLatched = false
            onDone()
        }
    }
}

/// The typing strip: a slice of the remote's dark glass, with the text in the display's ink.
final class KeyboardField: UITextField {
    var onEmptyBackspace: (() -> Void)?
    private var appliedNight: Bool?

    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .systemFont(ofSize: 17)
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        leftView = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 1))
        leftViewMode = .always
        rightView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        rightViewMode = .always
        autocapitalizationType = .none
        smartQuotesType = .no
        smartDashesType = .no
        keyboardAppearance = .dark
        returnKeyType = .default
        clearButtonMode = .never
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(_ theme: Theme) {
        guard appliedNight != theme.night else { return }
        appliedNight = theme.night
        backgroundColor = UIColor(theme.glass)
        textColor = UIColor(theme.glassText)
        tintColor = theme.traceUIColor
        dimColor = UIColor(theme.glassDim)
        show("TYPE ON YOUR MAC", color: UIColor(theme.glassDim))
    }

    /// Something went wrong with a key: shown in the empty strip for a moment, and read by VoiceOver.
    func say(_ text: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        UIAccessibility.post(notification: .announcement, argument: text.capitalized)
        show(text, color: textColor ?? .white)
        message?.cancel()
        message = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, let color = self.dimColor else { return }
            self.show("TYPE ON YOUR MAC", color: color)
        }
    }

    private var message: Task<Void, Never>?
    private var dimColor: UIColor?

    private func show(_ text: String, color: UIColor) {
        attributedPlaceholder = NSAttributedString(
            string: text,
            attributes: [
                .foregroundColor: color,
                .font: UIFont.monospacedSystemFont(ofSize: 12, weight: .medium),
                .kern: 1.4,
            ]
        )
    }

    /// With nothing in the buffer, backspace should still delete on the Mac.
    override func deleteBackward() {
        if (text ?? "").isEmpty {
            onEmptyBackspace?()
        } else {
            super.deleteBackward()
        }
    }
}

/// Esc, Tab, the arrows, a one-shot ⌘ latch, and a key to put the keyboard away, as icons above the
/// keyboard. Each gives a light tap.
final class AccessoryBar: UIInputView {
    private let commandButton = UIButton(type: .custom)
    private let tick = UIImpactFeedbackGenerator(style: .light)

    init(onKey: @escaping (KeyCode) -> Void, onCommand: @escaping () -> Void, onDone: @escaping () -> Void) {
        super.init(frame: CGRect(x: 0, y: 0, width: 0, height: 52), inputViewStyle: .default)
        autoresizingMask = .flexibleWidth
        backgroundColor = .clear

        // Its own dark tray, rounded like the keyboard under it: without one, the page behind
        // shows through and the white keys vanish on the light theme.
        let tray = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
        tray.layer.cornerRadius = 20
        tray.layer.cornerCurve = .continuous
        tray.clipsToBounds = true
        tray.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tray)

        func button(_ symbol: String, _ label: String, reuse: UIButton? = nil, action: @escaping () -> Void) -> UIButton {
            let button = reuse ?? UIButton(type: .custom)
            var config = UIButton.Configuration.plain()
            if symbol == "esc" {
                // Apple's escape symbol reads as "refresh"; the key's own word is clearer.
                var title = AttributedString("esc")
                title.font = .systemFont(ofSize: 16, weight: .semibold)
                config.attributedTitle = title
                config.titleLineBreakMode = .byClipping
            } else {
                config.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold))
            }
            config.baseForegroundColor = .white
            // The default padding leaves too little room in an eighth of the width: "esc" wrapped.
            config.contentInsets = .zero
            config.background.cornerRadius = 10
            button.configuration = config
            button.accessibilityLabel = label
            button.addAction(UIAction { [weak self] _ in
                self?.tick.impactOccurred(intensity: 0.5)
                action()
            }, for: .touchUpInside)
            return button
        }

        let buttons = [
            button("esc", "Escape") { onKey(.escape) },
            button("arrow.right.to.line", "Tab") { onKey(.tab) },
            button("arrow.left", "Left arrow") { onKey(.arrowLeft) },
            button("arrow.up", "Up arrow") { onKey(.arrowUp) },
            button("arrow.down", "Down arrow") { onKey(.arrowDown) },
            button("arrow.right", "Right arrow") { onKey(.arrowRight) },
            button("command", "Command, for the next key", reuse: commandButton) { onCommand() },
            button("keyboard.chevron.compact.down", "Done typing") { onDone() },
        ]
        let stack = UIStackView(arrangedSubviews: buttons)
        stack.distribution = .fillEqually
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        tray.contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            tray.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 6),
            tray.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -6),
            tray.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            tray.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: tray.contentView.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: tray.contentView.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: tray.contentView.topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: tray.contentView.bottomAnchor, constant: -2),
        ])
        tick.prepare()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// ⌘ lights up while it's waiting for the next key.
    func setCommandLatched(_ latched: Bool) {
        commandButton.configuration?.background.backgroundColor = latched ? UIColor.white.withAlphaComponent(0.28) : .clear
    }
}
