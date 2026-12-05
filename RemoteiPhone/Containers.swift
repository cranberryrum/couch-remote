import SwiftUI

// MARK: Containers shared by the sheets and My Macs

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.classic ? Radius.card : 18, style: .continuous)
        VStack(spacing: 0) { content }
            .background(theme.classic ? theme.controlFill : theme.keyTop, in: shape)
            .overlay {
                if !theme.classic { shape.strokeBorder(theme.keyHighlight, lineWidth: 1) }
            }
    }
}

/// A titled shelf: a label on an outer tray, the content set inside it with an even inset.
/// The tray's corners are the content's plus the inset, so the two curves run parallel.
struct Shelf<Content: View, Trailing: View>: View {
    let title: String
    /// The corner radius of what sits inside.
    var innerRadius: CGFloat = 18
    var inset: CGFloat = 6
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title.uppercased())
                    .font(Faces.label(10.5))
                    .tracking(1)
                    .foregroundStyle(theme.secondary)
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 14 - inset)
            .padding(.top, 13 - inset)
            .padding(.bottom, 11)
            content
        }
        .padding(inset)
        .background(
            theme.line.opacity(theme.night ? 1 : 0.45),
            in: RoundedRectangle(cornerRadius: innerRadius + inset, style: .continuous)
        )
    }
}

extension Shelf where Trailing == EmptyView {
    init(_ title: String, innerRadius: CGFloat = 18, inset: CGFloat = 6, @ViewBuilder content: () -> Content) {
        self.init(title: title, innerRadius: innerRadius, inset: inset, trailing: { EmptyView() }, content: content)
    }
}

struct RowDivider: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.border)
            .frame(height: 1)
            .padding(.leading, 52)
    }
}

extension View {
    /// iPad: a centred column at a readable width rather than content stretched edge to edge.
    /// No effect on iPhone, which is narrower than the column.
    func readableColumn() -> some View {
        frame(maxWidth: 640).frame(maxWidth: .infinity)
    }

    /// Sheet heights for iPhone. On iPad a sheet is a centred form sheet, and a part-height detent
    /// only crops it, so there it takes the form sheet's full height.
    func sheetDetents(_ detents: Set<PresentationDetent>) -> some View {
        presentationDetents(UIDevice.current.userInterfaceIdiom == .pad ? [.large] : detents)
    }
}
