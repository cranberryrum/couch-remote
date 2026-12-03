import SwiftUI
import UIKit

/// The Recorder look: a white field instrument by day, the same object with the lights down at
/// night (graphite shell, amber text, so the phone doesn't light up the room).
///
/// `classic` keeps the old all-dark palette for the Pro screens, which haven't moved to Recorder yet.
struct Theme: Equatable {
    var night = false
    var classic = false

    var colorScheme: ColorScheme { classic || night ? .dark : .light }

    // MARK: Shell and keys

    /// The body of the device.
    var background: Color {
        if classic { return .black }
        return night ? Color(hex: 0x161617) : Color(hex: 0xECECEA)
    }
    var sheetBackground: Color {
        if classic { return Color(white: night ? 0.025 : 0.075) }
        return background
    }
    var surface: Color { Color(uiColor: surfaceUIColor) }
    var surfaceUIColor: UIColor {
        if classic { return UIColor(white: night ? 0 : 0.09, alpha: 1) }
        return night ? UIColor(hex: 0x212123) : UIColor(hex: 0xE4E4E1)
    }
    /// Hairlines between rows.
    var border: Color {
        if classic { return Color.white.opacity(night ? 0.05 : 0.08) }
        return night ? Color.white.opacity(0.06) : Color(hex: 0x1A1A1A).opacity(0.12)
    }
    /// The dark frame around key clusters and the display.
    /// Soft by design: a mid grey by day, a hair darker than the shell at night.
    var line: Color { night ? Color(hex: 0x0B0B0C) : Color(hex: 0xC6C6C1) }

    /// A key's face, top to bottom, and the lip under it that gives it depth.
    var keyTop: Color { night ? Color(hex: 0x29292B) : Color(hex: 0xF4F4F1) }
    var keyBottom: Color { night ? Color(hex: 0x1F1F21) : Color(hex: 0xE2E2DE) }
    var keyPressed: Color { night ? Color(hex: 0x1C1C1E) : Color(hex: 0xDDDDD8) }
    var keyLip: Color { night ? Color(hex: 0x111112) : Color(hex: 0xD3D3CE) }
    var keyHighlight: Color { night ? Color.white.opacity(0.05) : Color.white.opacity(0.9) }

    var controlFill: Color {
        if classic { return Color.white.opacity(night ? 0.05 : 0.09) }
        return night ? Color(hex: 0x1E1E20) : Color(hex: 0xE4E4E1)
    }
    var controlFillProminent: Color {
        if classic { return Color.white.opacity(night ? 0.09 : 0.15) }
        return night ? Color(hex: 0x262628) : Color(hex: 0xDCDCD8)
    }
    var controlFillPressed: Color {
        if classic { return Color.white.opacity(night ? 0.14 : 0.26) }
        return keyPressed
    }

    // MARK: Ink

    /// Icon / label color on the shell and keys.
    var foreground: Color {
        if classic { return night ? Color(red: 0.62, green: 0.45, blue: 0.30) : .white }
        return night ? Color(hex: 0xD08A3B) : Color(hex: 0x1A1A1A)
    }
    var secondary: Color {
        if classic { return night ? Color(red: 0.45, green: 0.33, blue: 0.22) : Color.white.opacity(0.45) }
        return night ? Color(hex: 0x7C5C36) : Color(hex: 0x7A7A76)
    }

    var good: Color {
        if classic { return night ? Color(red: 0.70, green: 0.45, blue: 0.18) : .green }
        return night ? Color(hex: 0xC98535) : Color(hex: 0x2FA35A)
    }
    var pending: Color {
        if classic { return night ? Color(red: 0.45, green: 0.30, blue: 0.14) : .orange }
        return night ? Color(hex: 0x8A5F2C) : Color(hex: 0xE0952B)
    }
    var bad: Color {
        if classic { return night ? Color(red: 0.50, green: 0.18, blue: 0.14) : .red }
        return night ? Color(hex: 0x8C3A28) : Color(hex: 0xE23B2E)
    }
    /// Signal red: the one colour on the device.
    var accent: Color {
        if classic { return night ? Color(red: 0.70, green: 0.45, blue: 0.18) : .white }
        return night ? Color(hex: 0xD08A3B) : Color(hex: 0xE23B2E)
    }

    // MARK: The glass display

    var glass: Color { night ? Color(hex: 0x0C0C0D) : Color(hex: 0x1B1B1D) }
    var glassText: Color { night ? Color(hex: 0xD08A3B) : Color(hex: 0xE9E9E5) }
    var glassDim: Color { night ? Color(hex: 0x6C5537) : Color(hex: 0x86868A) }
    /// The finger's trace on the glass.
    var traceUIColor: UIColor { night ? UIColor(hex: 0xD08A3B) : UIColor(hex: 0xE23B2E) }
    /// The small black chips on the shell.
    var chip: Color { night ? Color(hex: 0x0C0C0D) : Color(hex: 0x2C2C2E) }
    var chipText: Color { night ? Color(hex: 0xD08A3B) : Color(hex: 0xEDEDEA) }
    /// The speaker grille's holes.
    var grille: Color { night ? Color(hex: 0x0B0B0C) : Color(hex: 0xB4B4AF) }
}

/// One small scale of continuous corner radii, so nothing is rounded "by eye".
enum Radius {
    /// Small chips and inline buttons.
    static let chip: CGFloat = 12
    /// Buttons and tiles.
    static let control: CGFloat = 18
    /// Cards, list rows, banners.
    static let card: CGFloat = 22
    /// Big surfaces: the trackpad, sheets.
    static let surface: CGFloat = 28
}

extension View {
    /// Corners for every sheet. On iOS 26 and later the system rounds a sheet to follow the
    /// phone's own screen corners (concentric with the hardware), so we leave it alone; a fixed
    /// radius there would sit visibly off the device's curve. Earlier systems get our surface radius.
    @ViewBuilder
    func sheetCorners() -> some View {
        if #available(iOS 26, *) {
            self
        } else {
            presentationCornerRadius(Radius.surface)
        }
    }
}

/// The type: SF Pro for names, SF Mono for the instrument's labels and readouts.
enum Faces {
    /// Small uppercase key and status labels.
    static func label(_ size: CGFloat = 10) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
    /// Readouts on the display (latency, Mac name).
    static func readout(_ size: CGFloat = 11) -> Font { .system(size: size, weight: .regular, design: .monospaced) }
    /// The big thin clock.
    static func clock(_ size: CGFloat = 52) -> Font { .system(size: size, weight: .thin).monospacedDigit() }
}

/// Motion. UI animation is short and uses a strong ease-out (cubic-bezier(0.23, 1, 0.32, 1)): it
/// starts moving instantly, which is what makes an interface feel responsive. Nothing here uses
/// ease-in, nothing is longer than ~220 ms, and anything pressed many times a day only gets
/// press feedback, no decorative motion.
enum Motion {
    static func easeOut(_ duration: Double) -> Animation {
        .timingCurve(0.23, 1, 0.32, 1, duration: duration)
    }

    /// Press feedback on buttons.
    static let press = easeOut(0.14)
    /// A key going down: fast, so it feels mechanical.
    static let keyDown = easeOut(0.06)
    /// A key coming back up: a touch slower, with a little spring, like a switch returning.
    static let keyUp = Animation.spring(duration: 0.22, bounce: 0.25)
    /// Small state changes (toggling a strip, a chip appearing).
    static let quick = easeOut(0.18)
    /// Crossfades between whole screens, overlays.
    static let standard = easeOut(0.22)

    /// Pressed elements shrink slightly, so the interface visibly "hears" the touch.
    static let pressedScale: CGFloat = 0.97
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme()
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
