//
//  TextMorph.swift — a torph-style text morph for SwiftUI (iOS 17 / macOS 14+).
//
//  Port of torph (https://torph.lochie.me, MIT, Lochie Axon). Every grapheme
//  is its own view with a stable identity from MorphCore.diff, so SwiftUI
//  does the animation:
//    - kept characters slide to their new place          (layout animation)
//    - new characters scale up from 0.95 and fade in     (insertion transition)
//    - removed characters scale to 0.95 and fade out     (removal transition)
//    - digits in numbers roll vertically through a soft edge mask
//    - runs of ≥6 new/removed characters scale together around their centre
//
//  Usage:
//    TextMorph(label)                       // any String
//    TextMorph(value: total, decimals: 2)   // numbers roll by place value
//      .font(.title.monospacedDigit())
//
//  Drop-in, no dependencies. Fonts, colours and the like come from the
//  environment, the same as Text.
//

import SwiftUI

// MARK: - Public view

public struct TextMorph: View {
    private let text: String
    private let config: TextMorphConfig
    @State private var model: TextMorphModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ text: String, config: TextMorphConfig = .init()) {
        self.text = text
        self.config = config
        _model = State(initialValue: TextMorphModel(text: text, config: config))
    }

    /// A number, formatted with `decimals` fraction digits in `locale`.
    public init(value: Double, decimals: Int? = nil, locale: Locale = .current, config: TextMorphConfig = .init()) {
        var style = FloatingPointFormatStyle<Double>.number.locale(locale)
        if let decimals { style = style.precision(.fractionLength(decimals)) }
        var config = config
        config.locale = locale
        self.init(value.formatted(style), config: config)
    }

    private var still: Bool { config.disabled || (config.respectReducedMotion && reduceMotion) }

    public var body: some View {
        content
            .onChange(of: text) { _, new in
                if still {
                    model.update(new, cursorIndex: config.cursorIndex)
                } else {
                    withAnimation(config.timing.animation) {
                        model.update(new, cursorIndex: config.cursorIndex)
                    } completion: {
                        config.onAnimationComplete?()
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    @ViewBuilder private var content: some View {
        if config.disabled {
            Text(text)
        } else if still {
            // Reduced motion is gentler, not none: a short opacity crossfade, no slide or roll.
            Text(text)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.15), value: text)
        } else {
            let edge = config.fadeEdge
            let overscan = config.overscan
            MorphFlowLayout(alignment: config.alignment) {
                ForEach(model.items) { item in
                    Glyph(item: item)
                        .transition(MorphTransition(item: item, plan: model.plan, timing: config.timing, scaleExit: config.scale))
                        .layoutValue(key: MorphBreakKey.self, value: item.role)
                }
            }
            // torph's edge mask: rolling digits fade through a soft band just
            // outside the line box. The mask only limits vertically; it spills
            // `overscan` points sideways so exiting characters that sit past
            // the new width stay visible while they leave.
            .padding(.vertical, edge)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: edge)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: edge)
                }
                .padding(.horizontal, -overscan)
            }
            .padding(.vertical, -edge)
        }
    }
}

public struct TextMorphConfig {
    public var timing: MorphTiming = .curve()
    /// Scale exiting characters down to 0.95.
    public var scale = true
    /// Roll numeric words by place value.
    public var numbers = true
    public var locale: Locale = .current
    /// Caret position (in UTF-16 units) for a field someone is typing in.
    public var cursorIndex: Int?
    public var alignment: HorizontalAlignment = .leading
    /// Height of the soft top/bottom edge digits roll through (~0.15 × font size).
    public var fadeEdge: CGFloat = 3
    /// How far exiting characters may sit past the new width and stay visible.
    public var overscan: CGFloat = 400
    public var disabled = false
    public var respectReducedMotion = true
    public var onAnimationComplete: (() -> Void)?

    public init(
        timing: MorphTiming = .curve(), scale: Bool = true, numbers: Bool = true, locale: Locale = .current,
        cursorIndex: Int? = nil, alignment: HorizontalAlignment = .leading, fadeEdge: CGFloat = 3,
        overscan: CGFloat = 400, disabled: Bool = false, respectReducedMotion: Bool = true,
        onAnimationComplete: (() -> Void)? = nil
    ) {
        self.timing = timing; self.scale = scale; self.numbers = numbers; self.locale = locale
        self.cursorIndex = cursorIndex; self.alignment = alignment; self.fadeEdge = fadeEdge
        self.overscan = overscan; self.disabled = disabled; self.respectReducedMotion = respectReducedMotion
        self.onAnimationComplete = onAnimationComplete
    }
}

public struct MorphTiming: Sendable {
    /// The movement animation (slides, scales, rolls).
    public var animation: Animation
    /// Seconds the fades are timed against (the spring's settle time for springs).
    public var duration: Double

    /// torph's default: 400ms cubic-bezier(0.19, 1, 0.22, 1).
    public static func curve(_ duration: Double = 0.4, _ x1: Double = 0.19, _ y1: Double = 1, _ x2: Double = 0.22, _ y2: Double = 1) -> MorphTiming {
        MorphTiming(animation: .timingCurve(x1, y1, x2, y2, duration: duration), duration: duration)
    }

    /// Physics spring; fades are timed off how long it takes to settle.
    public static func spring(stiffness: Double = 100, damping: Double = 10, mass: Double = 1) -> MorphTiming {
        MorphTiming(
            animation: .interpolatingSpring(mass: mass, stiffness: stiffness, damping: damping),
            duration: MorphCore.springDuration(stiffness: stiffness, damping: damping, mass: mass)
        )
    }
}

// MARK: - Rendering

private struct Glyph: View {
    let item: MorphItem
    var body: some View {
        switch item.role {
        case .newline: Color.clear.frame(width: 0, height: 0)
        default: Text(verbatim: item.string).fixedSize()
        }
    }
}

nonisolated enum MorphRole: Equatable, Sendable { case glyph, space, newline }

private nonisolated struct MorphBreakKey: LayoutValueKey {
    static let defaultValue: MorphRole = .glyph
}

/// Lays glyphs out on a baseline, wrapping at spaces and breaking at newlines.
private struct MorphFlowLayout: Layout {
    var alignment: HorizontalAlignment

    struct Line { var range: Range<Int>; var width: CGFloat; var ascent: CGFloat; var descent: CGFloat }

    func lines(_ subviews: Subviews, maxWidth: CGFloat) -> ([Line], [CGSize]) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var lines: [Line] = []
        var start = 0, x: CGFloat = 0
        func close(_ end: Int) {
            var ascent: CGFloat = 0, descent: CGFloat = 0
            for i in start..<end where subviews[i][MorphBreakKey.self] != .newline {
                let d = subviews[i].dimensions(in: .unspecified)
                ascent = max(ascent, d[VerticalAlignment.firstTextBaseline])
                descent = max(descent, d.height - d[VerticalAlignment.firstTextBaseline])
            }
            lines.append(Line(range: start..<end, width: x, ascent: ascent, descent: descent))
            start = end; x = 0
        }
        var i = 0
        while i < subviews.count {
            let role = subviews[i][MorphBreakKey.self]
            if role == .newline { close(i + 1); i += 1; continue }
            // Wrap before a word that would overflow.
            if role == .glyph, i == start || subviews[i - 1][MorphBreakKey.self] != .glyph {
                var end = i, w: CGFloat = 0
                while end < subviews.count, subviews[end][MorphBreakKey.self] == .glyph { w += sizes[end].width; end += 1 }
                if x > 0, x + w > maxWidth { close(i) }
            }
            x += sizes[i].width
            i += 1
        }
        if start < subviews.count || lines.isEmpty { close(subviews.count) }
        return (lines, sizes)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (lines, _) = lines(subviews, maxWidth: proposal.width ?? .infinity)
        return CGSize(width: lines.map(\.width).max() ?? 0, height: lines.reduce(0) { $0 + $1.ascent + $1.descent })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (lines, sizes) = lines(subviews, maxWidth: proposal.width ?? bounds.width)
        var y = bounds.minY
        for line in lines {
            let slack = bounds.width - line.width
            var x = bounds.minX + (alignment == .center ? slack / 2 : alignment == .trailing ? slack : 0)
            for i in line.range {
                let d = subviews[i].dimensions(in: .unspecified)
                let top = y + line.ascent - (subviews[i][MorphBreakKey.self] == .newline ? 0 : d[VerticalAlignment.firstTextBaseline])
                subviews[i].place(at: CGPoint(x: x, y: top), proposal: .unspecified)
                x += sizes[i].width
            }
            y += line.ascent + line.descent
        }
    }
}

/// Exit plans are decided when the text changes, after the leaving views'
/// last render — so the transition reads them from this box at removal time.
final class ExitPlan: @unchecked Sendable {
    var groups: [String: MorphGroup] = [:]
}

private struct MorphTransition: Transition {
    let item: MorphItem
    let plan: ExitPlan
    let timing: MorphTiming
    let scaleExit: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let appearing = phase == .willAppear
        let gone = !phase.isIdentity
        let d = timing.duration
        let group = gone ? (appearing ? item.enterGroup : plan.groups[item.id]) : nil

        var scale: CGFloat = 1
        var anchor = UnitPoint.center
        var roll: CGFloat = 0
        var fade = Animation.linear(duration: d * MorphCore.Motion.exitFade)

        if let group {
            // Scale the whole run around its centre (assumes even glyph widths).
            scale = gone ? MorphCore.Motion.groupScale : 1
            anchor = UnitPoint(x: 0.5 + (CGFloat(group.count - 1) / 2 - CGFloat(group.index)), y: 0.5)
            fade = .linear(duration: d * (appearing ? 0.35 : 0.45))
        } else if let kind = item.kind {
            roll = gone ? (appearing && kind == .digit ? -1 : 1) : 0
            fade = .linear(duration: d * (appearing ? MorphCore.Motion.digitEnterFade : MorphCore.Motion.digitExitFade))
        } else {
            scale = gone && (appearing || scaleExit) ? MorphCore.Motion.charScale : 1
            fade = appearing
                ? .linear(duration: d * MorphCore.Motion.enterFade).delay(d * MorphCore.Motion.enterDelay)
                : .linear(duration: d * MorphCore.Motion.exitFade)
        }
        let travel = roll
        return content
            .scaleEffect(scale, anchor: anchor)
            .visualEffect { view, proxy in view.offset(y: travel * proxy.size.height) }
            .animation(fade) { $0.opacity(gone ? 0 : 1) }
    }
}

// MARK: - Model

struct MorphGroup: Equatable, Sendable { var index: Int; var count: Int }

struct MorphItem: Identifiable, Equatable {
    var id: String
    var string: String
    var kind: MorphKind?
    var role: MorphRole
    var enterGroup: MorphGroup?
}

@MainActor @Observable
final class TextMorphModel {
    private(set) var items: [MorphItem]
    @ObservationIgnored private var text: String
    @ObservationIgnored private var segments: [MorphSegment]
    @ObservationIgnored private let config: TextMorphConfig
    @ObservationIgnored let plan = ExitPlan()

    init(text: String, config: TextMorphConfig) {
        self.text = text
        self.config = config
        segments = MorphCore.segmentText(text, numbers: config.numbers)
        items = MorphCore.renderItems(segments)
    }

    func update(_ next: String, cursorIndex: Int?) {
        guard next != text else { return }
        text = next
        segments = MorphCore.diff(segments, next, numbers: config.numbers, cursorIndex: cursorIndex,
                                  decimal: config.locale.decimalSeparator ?? ".")
        var nextItems = MorphCore.renderItems(segments)
        let before = Set(items.map(\.id)), after = Set(nextItems.map(\.id))
        plan.groups = Self.groups(items) { !after.contains($0.id) }
        let entering = Self.groups(nextItems) { !before.contains($0.id) }
        for i in nextItems.indices { nextItems[i].enterGroup = entering[nextItems[i].id] }
        items = nextItems
    }

    /// Runs of ≥ groupMin consecutive items matching `pred` scale as one group.
    static func groups(_ items: [MorphItem], where pred: (MorphItem) -> Bool) -> [String: MorphGroup] {
        var out: [String: MorphGroup] = [:], run: [String] = []
        func flush() {
            if run.count >= MorphCore.Motion.groupMin {
                for (i, id) in run.enumerated() { out[id] = MorphGroup(index: i, count: run.count) }
            }
            run = []
        }
        for item in items { if pred(item) { run.append(item.id) } else { flush() } }
        flush()
        return out
    }
}

// MARK: - Core (platform-free diff, ported from torph)

public enum MorphKind: String, Sendable { case digit, symbol }

public struct MorphSegment: Equatable, Sendable {
    public var id: String
    public var string: String
    public var kind: MorphKind?
}

public enum MorphCore {
    enum Motion {
        static let charScale: CGFloat = 0.95
        static let groupMin = 6
        static let groupScale: CGFloat = 0.8
        static let exitFade = 0.25
        static let enterFade = 0.5
        static let enterDelay = 0.25
        static let digitExitFade = 0.45
        static let digitEnterFade = 0.25
    }

    static let nbsp = "\u{00A0}"
    static let groupSeparators: Set<Character> = [".", ",", "'", "\u{00A0}", "\u{202F}", "\u{2009}", "\u{2007}"]
    static let leadingAffixes: Set<Character> = ["+", "-", "\u{2212}", "(", "#"]
    static let trailingAffixes: Set<Character> = ["%", ".", ",", "!", "?", ":", ";", ")", "\"", "'", "\u{201D}", "\u{2019}"]
    static let numberWordKey = "\u{0}#"
    static let midNumLet: Set<Character> = [".", "'", "\u{2019}"]
    static let midNum: Set<Character> = [",", ";"]

    nonisolated(unsafe) static var counter = 0
    static func freshId() -> String { defer { counter += 1 }; return "\u{0}n\(counter)" }

    // Helpers

    static func isDigit(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return a >= 48 && a <= 57
    }
    static func isDigit(_ s: String) -> Bool { s.count == 1 && isDigit(s.first!) }
    static func hasDigit(_ s: String) -> Bool { s.contains(where: isDigit) }
    static func isGroupSep(_ s: String) -> Bool { s.count == 1 && groupSeparators.contains(s.first!) }
    static func stripNumeric(_ s: String) -> String { String(s.filter { !isDigit($0) && !groupSeparators.contains($0) }) }
    static func isCurrency(_ c: Character) -> Bool { c.unicodeScalars.first?.properties.generalCategory == .currencySymbol }
    static func kindOf(_ s: String) -> MorphKind { isDigit(s) ? .digit : .symbol }
    static func graphemes(_ s: String) -> [String] { s.map(String.init) }

    public static func isNumericWord(_ word: String) -> Bool {
        let c = Array(word)
        var s = 0, e = c.count
        while s < e, leadingAffixes.contains(c[s]) || isCurrency(c[s]) { s += 1 }
        while e > s, trailingAffixes.contains(c[e - 1]) || isCurrency(c[e - 1]) { e -= 1 }
        guard s < e, isDigit(c[s]), isDigit(c[e - 1]) else { return false }
        for k in s..<e where !isDigit(c[k]) && !groupSeparators.contains(c[k]) { return false }
        return true
    }

    /// Longest common subsequence; matched index pairs.
    static func lcs<T: Equatable>(_ a: [T], _ b: [T]) -> ([Int], [Int]) {
        let n = a.count, m = b.count
        var ai: [Int] = [], bi: [Int] = []
        var p = 0
        while p < n, p < m, a[p] == b[p] { ai.append(p); bi.append(p); p += 1 }
        if p == n || p == m { return (ai, bi) }
        let w = m - p + 1
        var t = [UInt32](repeating: 0, count: (n - p + 1) * w)
        var i = n - 1
        while i >= p {
            let row = (i - p) * w, next = row + w
            var j = m - 1
            while j >= p {
                let c = j - p
                t[row + c] = a[i] == b[j] ? t[next + c + 1] + 1 : max(t[next + c], t[row + c + 1])
                j -= 1
            }
            i -= 1
        }
        i = p
        var j = p
        while i < n, j < m {
            if a[i] == b[j] { ai.append(i); bi.append(j); i += 1; j += 1 }
            else if t[(i - p + 1) * w + j - p] >= t[(i - p) * w + j - p + 1] { i += 1 }
            else { j += 1 }
        }
        return (ai, bi)
    }

    struct IdPool {
        var used = Set<String>()
        mutating func reserve(_ id: String) { used.insert(id) }
        func has(_ id: String) -> Bool { used.contains(id) }
        mutating func take(_ id: String) -> String {
            if !used.contains(id) { used.insert(id); return id }
            var n = 1
            while used.contains("\(id)~\(n)") { n += 1 }
            used.insert("\(id)~\(n)")
            return "\(id)~\(n)"
        }
    }

    // Segmentation (UAX #29-ish, matches Intl.Segmenter on common UI text)

    static func isWordChar(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }

    static func words(_ text: String) -> [(String, Int)] {
        let g = Array(text)
        var out: [(String, Int)] = []
        var index = 0, i = 0
        while i < g.count {
            let start = i
            if g[i] == " " || g[i] == "\t" {
                while i < g.count, g[i] == " " || g[i] == "\t" { i += 1 }
            } else if isWordChar(g[i]) {
                i += 1
                while i < g.count {
                    if isWordChar(g[i]) { i += 1; continue }
                    if i + 1 < g.count {
                        let mid = g[i], after = g[i + 1], before = g[i - 1]
                        if midNumLet.contains(mid), isWordChar(after) { i += 2; continue }
                        if midNum.contains(mid), isDigit(before), isDigit(after) { i += 2; continue }
                    }
                    break
                }
            } else { i += 1 }
            let seg = String(g[start..<i])
            out.append((seg, index))
            index += seg.utf16.count
        }
        return out
    }

    static func segmentRun(_ text: String, words wordMode: Bool, offset: Int, ids: inout IdPool) -> [MorphSegment] {
        var raw: [(String, Int)]
        if wordMode { raw = words(text) } else {
            var index = 0
            raw = graphemes(text).map { g in defer { index += g.utf16.count }; return (g, index) }
        }
        return raw.map { seg, index in
            let at = offset + index
            if seg == " " { return MorphSegment(id: ids.take("space-\(at)"), string: nbsp) }
            let id = ids.has(seg) ? ids.take("\(seg)-\(at)") : ids.take(seg)
            return MorphSegment(id: id, string: seg)
        }
    }

    // Numbers

    static func indices(_ chars: [String], from: Int = 0, to: Int? = nil, _ pred: (String) -> Bool) -> [Int] {
        let end = to ?? chars.count
        guard from < end else { return [] }
        return (from..<end).filter { pred(chars[$0]) }
    }

    static func matchByCursor(_ prev: [String], _ next: [String], cursor: Int, decimal: String) -> [Int: Int] {
        var map: [Int: Int] = [:]
        let isSep = { (c: String) in c != decimal && isGroupSep(c) }
        let p = indices(prev) { !isSep($0) }, n = indices(next) { !isSep($0) }
        func link(_ ni: Int, _ pi: Int) { map[n[ni]] = p[pi] }
        var caret = 0
        while caret < n.count, n[caret] < cursor { caret += 1 }
        let delta = n.count - p.count
        if delta > 0 {
            let stop = caret - delta
            var i = 0
            while i < stop, i < p.count { link(i, i); i += 1 }
            for i in caret..<max(caret, n.count) { let j = i - delta; if j >= 0, j < p.count { link(i, j) } }
        } else if delta < 0 {
            var i = 0
            while i < caret, i < n.count { link(i, i); i += 1 }
            for i in caret..<max(caret, n.count) { let j = i - delta; if j >= 0, j < p.count { link(i, j) } }
        } else {
            for i in 0..<n.count where next[n[i]] == prev[p[i]] { link(i, i) }
        }
        let ps = indices(prev, isSep), ns = indices(next, isSep)
        var k = 1
        while k <= ps.count, k <= ns.count {
            let a = ps[ps.count - k], b = ns[ns.count - k]
            if prev[a] == next[b] { map[b] = a }
            k += 1
        }
        return map
    }

    static func matchByPlace(_ prev: [String], _ next: [String], decimal: String) -> [Int: Int] {
        var map: [Int: Int] = [:]
        var i = 0
        while i < prev.count, i < next.count, prev[i] == next[i], !isDigit(prev[i]) { map[i] = i; i += 1 }
        var pe = prev.count, ne = next.count
        while pe > i, ne > i, prev[pe - 1] == next[ne - 1], !isDigit(prev[pe - 1]) {
            map[ne - 1] = pe - 1; pe -= 1; ne -= 1
        }
        func lastDecimal(_ c: [String], _ from: Int, _ to: Int) -> Int {
            var k = to - 1
            while k >= from { if c[k] == decimal { return k }; k -= 1 }
            return to
        }
        let pd = lastDecimal(prev, i, pe), nd = lastDecimal(next, i, ne)
        let pInt = indices(prev, from: i, to: pd, isDigit).count
        let nInt = indices(next, from: i, to: nd, isDigit).count
        if pInt > 0, nInt > 0, abs(pInt - nInt) >= 3 { return map }

        func matchSymbol(_ a: Int, _ b: Int) { if !isDigit(prev[a]), prev[a] == next[b] { map[b] = a } }
        func matchDigits(_ ps: Int, _ pEnd: Int, _ ns: Int, _ nEnd: Int, fromRight: Bool) -> Bool {
            let P = indices(prev, from: ps, to: pEnd, isDigit), N = indices(next, from: ns, to: nEnd, isDigit)
            if P.count == N.count || !fromRight {
                for k in 0..<min(P.count, N.count) where prev[P[k]] == next[N[k]] { map[N[k]] = P[k] }
                return false
            }
            let (a, b) = lcs(Array(P.map { prev[$0] }.reversed()), Array(N.map { next[$0] }.reversed()))
            for k in a.indices { map[N[N.count - 1 - b[k]]] = P[P.count - 1 - a[k]] }
            return !a.isEmpty
        }
        if !matchDigits(i, pd, i, nd, fromRight: true) {
            var d = 1
            while pd - d >= i, nd - d >= i { matchSymbol(pd - d, nd - d); d += 1 }
        }
        if pd < pe, nd < ne {
            map[nd] = pd
            var d = 1
            while pd + d < pe, nd + d < ne { matchSymbol(pd + d, nd + d); d += 1 }
            _ = matchDigits(pd + 1, pe, nd + 1, ne, fromRight: false)
        }
        return map
    }

    static func segmentNumber(_ value: String, prev: [MorphSegment]? = nil, cursorIndex: Int? = nil, decimal: String = ".") -> [MorphSegment] {
        let chars = graphemes(value)
        let shown = { (c: String) in c == " " ? nbsp : c }
        guard let prev, !prev.isEmpty else {
            return chars.map { MorphSegment(id: freshId(), string: shown($0), kind: kindOf($0)) }
        }
        let prevChars = prev.map { $0.string == nbsp ? " " : $0.string }
        let map = cursorIndex.map { matchByCursor(prevChars, chars, cursor: $0, decimal: decimal) }
            ?? matchByPlace(prevChars, chars, decimal: decimal)
        var used = Set(map.values.map { prev[$0].id })
        return chars.enumerated().map { i, c in
            if let pi = map[i] { return MorphSegment(id: prev[pi].id, string: shown(c), kind: kindOf(c)) }
            var id = freshId()
            while used.contains(id) { id = freshId() }
            used.insert(id)
            return MorphSegment(id: id, string: shown(c), kind: kindOf(c))
        }
    }

    // Words

    struct Word { var word: String; var segments: [MorphSegment] }

    static func isBreak(_ s: MorphSegment) -> Bool { s.string == nbsp || s.string == "\n" }

    static func wordsOf(_ segments: [MorphSegment]) -> [Word] {
        var out: [Word] = [], run: [MorphSegment] = []
        func flush() { if !run.isEmpty { out.append(Word(word: run.map(\.string).joined(), segments: run)); run = [] } }
        for s in segments { if isBreak(s) { flush() } else { run.append(s) } }
        flush()
        return out
    }

    static func expandNumbers(_ segments: [MorphSegment]) -> [MorphSegment] {
        var out: [MorphSegment] = [], run: [MorphSegment] = []
        func flush() {
            guard !run.isEmpty else { return }
            let word = run.map(\.string).joined()
            out += isNumericWord(word) ? segmentNumber(word) : run
            run = []
        }
        for s in segments { if isBreak(s) { flush(); out.append(s) } else { run.append(s) } }
        flush()
        return out
    }

    public static func segmentText(_ text: String, numbers: Bool = true) -> [MorphSegment] {
        var ids = IdPool()
        var out: [MorphSegment] = []
        if text.contains("\n") {
            var offset = 0
            for (li, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                if li > 0 { out.append(MorphSegment(id: ids.take("newline-\(offset)"), string: "\n")); offset += 1 }
                if !line.isEmpty { out += segmentRun(String(line), words: true, offset: offset, ids: &ids) }
                offset += line.utf16.count
            }
        } else {
            out = segmentRun(text, words: text.contains(" "), offset: 0, ids: &ids)
        }
        return numbers ? expandNumbers(out) : out
    }

    static func splitWord(_ w: Word) -> [MorphSegment] {
        guard w.segments.count == 1 else { return w.segments }
        let parts = graphemes(w.word)
        guard parts.count > 1 else { return w.segments }
        return parts.enumerated().map { MorphSegment(id: "\(w.segments[0].id):\($0)", string: $1) }
    }

    static func similarity(_ a: String, _ b: String) -> Double {
        if hasDigit(a) || hasDigit(b), stripNumeric(a) == stripNumeric(b) { return 1 }
        if a.isEmpty || b.isEmpty { return 0 }
        let ga = graphemes(a), gb = graphemes(b)
        return Double(lcs(ga, gb).0.count) / Double(max(ga.count, gb.count))
    }

    enum Plan { case fresh, reuse(Int), morph(Int), number(Int) }

    /// Match `text` against the segments on screen; ids that survive persist.
    public static func diff(_ prev: [MorphSegment], _ text: String, numbers: Bool = true, cursorIndex: Int? = nil, decimal: String = ".") -> [MorphSegment] {
        if prev.isEmpty { return segmentText(text, numbers: numbers) }
        let hasSpace = text.contains(" ") || text.contains(nbsp)
        let multiline = text.contains("\n")
        let prevWords = wordsOf(prev)
        let isNum = { (w: String) in numbers && isNumericWord(w) }
        let key = { (w: String) in isNum(w) ? numberWordKey : w }
        let anyDigits = numbers && (hasDigit(text) || prevWords.contains { hasDigit($0.word) })
        if prevWords.count <= 1, !hasSpace, !multiline, !anyDigits { return segmentText(text, numbers: numbers) }

        var nextWords: [String] = [], gaps: [[String]] = [], pending: [String] = [], current = ""
        for ch in text {
            if ch == " " || ch == "\u{00A0}" || ch == "\n" {
                if !current.isEmpty { gaps.append(pending); nextWords.append(current); pending = []; current = "" }
                pending.append(String(ch))
            } else { current.append(ch) }
        }
        if !current.isEmpty { gaps.append(pending); nextWords.append(current); pending = [] }
        let trailing = pending
        let prevStrings = prevWords.map(\.word)
        if prevStrings.count * nextWords.count > 1_000_000 { return segmentText(text, numbers: numbers) }

        let (pm, nm) = lcs(prevStrings.map(key), nextWords.map(key))
        let pSet = Set(pm), nSet = Set(nm)
        var exact: [Int: Int] = [:]
        for (k, n) in nm.enumerated() { exact[n] = pm[k] }
        var unmatchedPrev = prevStrings.indices.filter { !pSet.contains($0) }
        var unmatchedNext = nextWords.indices.filter { !nSet.contains($0) }
        var claimed = Set<Int>()
        for n in unmatchedNext {
            for p in unmatchedPrev where !claimed.contains(p) && key(nextWords[n]) == key(prevStrings[p]) {
                exact[n] = p; claimed.insert(p); break
            }
        }
        if !claimed.isEmpty {
            unmatchedPrev = unmatchedPrev.filter { !claimed.contains($0) }
            unmatchedNext = unmatchedNext.filter { exact[$0] == nil }
        }

        func matchedBefore(_ count: Int, _ matched: Set<Int>) -> [Int] {
            var out: [Int] = [], r = 0
            for i in 0..<count { out.append(r); if matched.contains(i) { r += 1 } }
            return out
        }
        var fuzzy: [Int: Int] = [:], fuzzyUsed = Set<Int>()
        let pRank = matchedBefore(prevStrings.count, pSet), nRank = matchedBefore(nextWords.count, nSet)
        if unmatchedPrev.count * unmatchedNext.count <= 2500 {
            for n in unmatchedNext {
                var best = -1, bestScore = 0.4
                for p in unmatchedPrev where !fuzzyUsed.contains(p) && pRank[p] == nRank[n] {
                    let score = similarity(prevStrings[p], nextWords[n])
                    if score > bestScore { bestScore = score; best = p }
                }
                if best >= 0 { fuzzy[n] = best; fuzzyUsed.insert(best) }
            }
        }

        let plans: [Plan] = nextWords.enumerated().map { i, w in
            let e = exact[i]
            guard let oi = e ?? fuzzy[i] else { return .fresh }
            if isNum(w) { return .number(oi) }
            return e != nil ? .reuse(oi) : .morph(oi)
        }
        let numberCount = plans.filter { if case .number = $0 { return true }; return false }.count
        let cursor = numberCount == 1 ? cursorIndex : nil
        var ids = IdPool()
        for plan in plans {
            switch plan {
            case .fresh: continue
            case .reuse(let oi): prevWords[oi].segments.forEach { ids.reserve($0.id) }
            case .morph(let oi), .number(let oi):
                let w = prevWords[oi]
                if w.segments.count == 1 {
                    for k in 0..<graphemes(w.word).count { ids.reserve("\(w.segments[0].id):\(k)") }
                } else { w.segments.forEach { ids.reserve($0.id) } }
            }
        }

        var out: [MorphSegment] = []
        var offset = 0
        func pushGap(_ gap: [String]) {
            for g in gap {
                out.append(g == "\n"
                    ? MorphSegment(id: ids.take("newline-\(offset)"), string: "\n")
                    : MorphSegment(id: ids.take("space-\(offset)"), string: nbsp))
                offset += 1
            }
        }
        for (i, w) in nextWords.enumerated() {
            pushGap(i < gaps.count ? gaps[i] : (i > 0 ? [" "] : []))
            switch plans[i] {
            case .reuse(let oi): out += prevWords[oi].segments
            case .number(let oi):
                let parts = splitWord(prevWords[oi]).map { s in var s = s; s.kind = s.kind ?? kindOf(s.string); return s }
                out += segmentNumber(w, prev: parts, cursorIndex: cursor.map { $0 - offset }, decimal: decimal)
            case .morph(let oi):
                let pw = prevWords[oi]
                let parts = splitWord(pw)
                let from = graphemes(pw.word), to = graphemes(w)
                let (a, b) = lcs(from, to)
                var kept: [Int: MorphSegment] = [:]
                for (k, ai) in a.enumerated() where ai < parts.count { kept[b[k]] = parts[ai] }
                for (k, c) in to.enumerated() {
                    out.append(MorphSegment(id: kept[k]?.id ?? ids.take("\(w)~\(k)"), string: c))
                }
            case .fresh:
                if isNum(w) { out += segmentNumber(w) } else { out.append(MorphSegment(id: ids.take(w), string: w)) }
            }
            offset += w.utf16.count
        }
        pushGap(trailing)
        return out
    }

    /// One item per grapheme; a word "World" becomes World:0…World:4, the ids
    /// diff gives its letters if the word later morphs.
    static func renderItems(_ segments: [MorphSegment]) -> [MorphItem] {
        var out: [MorphItem] = []
        for s in segments {
            if s.string == "\n" { out.append(MorphItem(id: s.id, string: "\n", role: .newline)); continue }
            let role: MorphRole = s.string == nbsp ? .space : .glyph
            let parts = graphemes(s.string)
            if parts.count <= 1 { out.append(MorphItem(id: s.id, string: s.string, kind: s.kind, role: role)) }
            else { for (i, g) in parts.enumerated() { out.append(MorphItem(id: "\(s.id):\(i)", string: g, kind: s.kind, role: role)) } }
        }
        if out.isEmpty { out.append(MorphItem(id: "empty", string: "\u{200B}", role: .glyph)) }
        return out
    }

    /// Seconds a spring takes to settle (torph times the fades off this).
    static func springDuration(stiffness: Double, damping: Double, mass: Double, precision: Double = 0.001) -> Double {
        let omega = (stiffness / mass).squareRoot()
        let zeta = damping / (2 * (stiffness * mass).squareRoot())
        func at(_ t: Double) -> Double {
            if zeta < 1 {
                let wd = omega * (1 - zeta * zeta).squareRoot()
                return 1 - exp(-zeta * omega * t) * (cos(wd * t) + (zeta * omega / wd) * sin(wd * t))
            }
            let r = (zeta * zeta - 1).squareRoot(), s1 = -omega * (zeta + r), s2 = -omega * (zeta - r)
            let c = -s1 / (s2 - s1)
            return 1 - (1 - c) * exp(s1 * t) - c * exp(s2 * t)
        }
        var settled = 0.0, t = 0.0
        while t < 10 {
            if abs(at(t) - 1) > precision { settled = 0 } else {
                settled += 0.001
                if settled > 0.1 { return ceil((t - settled + 0.001) * 1000) / 1000 }
            }
            t += 0.001
        }
        return 10
    }
}

#Preview {
    struct Demo: View {
        @State private var i = 0
        let labels = ["Save", "Saved", "Add to cart", "Added to cart", "$1,204", "$1,318", "Hello World", "Hello Claude"]
        var body: some View {
            VStack(spacing: 24) {
                TextMorph(labels[i % labels.count]).font(.largeTitle.weight(.semibold).monospacedDigit())
                Button("Next") { i += 1 }
            }
            .padding()
        }
    }
    return Demo()
}
