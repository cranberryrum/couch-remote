/// Joins the parts of one clipboard copy (see `ClipboardPart`). The link is ordered, so parts
/// arrive as 0, 1, 2…; anything else (a part from another copy, a gap, a changed count) drops the
/// copy in progress rather than putting half of it on the clipboard. Holds at most
/// `Message.maxClipboardBytes`.
public struct ClipboardAssembler: Sendable {
    private var parts = PartAssembler(maxBytes: Message.maxClipboardBytes)

    public init() {}

    /// The whole text once its last part arrives, otherwise nil.
    public mutating func add(_ part: ClipboardPart) -> String? {
        parts.add(transferID: part.transferID, index: part.index, count: part.count, bytes: part.bytes)
            .map { String(decoding: $0, as: UTF8.self) }
    }

    /// Drops a copy in progress, e.g. when the phone disconnects.
    public mutating func reset() { parts.reset() }
}
