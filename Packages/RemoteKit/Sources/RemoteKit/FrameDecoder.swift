/// Length-prefixed framing: `[length: u32 big-endian][payload]`.
public enum Frame {
    /// The most either app sends. A receiver treats anything larger as a corrupt stream, not buffered.
    public static let maxPayloadLength = 1024
    /// What the iPhone app accepts: Macs up to 0.4.0 could send a sound-output list longer than
    /// `maxPayloadLength` (at most 4066 bytes).
    public static let maxPayloadLengthFromMac = 4096

    public static func encode(_ message: Message) -> [UInt8] {
        let payload = message.encoded()
        assert(payload.count <= maxPayloadLength, "The other app would drop the link over this message")
        let length = UInt32(payload.count)
        var out: [UInt8] = []
        out.reserveCapacity(4 + payload.count)
        for shift in stride(from: 24, through: 0, by: -8) {
            out.append(UInt8(truncatingIfNeeded: length >> UInt32(shift)))
        }
        out.append(contentsOf: payload)
        return out
    }
}

/// Reassembles messages from an arbitrary chunking of the TCP byte stream.
///
/// After `next()` throws, the stream is desynchronized (or hostile): drop the connection.
public struct FrameDecoder: Sendable {
    private var buffer: [UInt8] = []
    private var readIndex = 0
    private let maxPayloadLength: Int

    public init(maxPayloadLength: Int = Frame.maxPayloadLength) {
        self.maxPayloadLength = maxPayloadLength
    }

    public mutating func append(_ bytes: [UInt8]) {
        buffer.append(contentsOf: bytes)
    }

    /// Returns the next complete message, or `nil` if more bytes are needed.
    ///
    /// A well-framed message this build can't decode (from a newer peer) is skipped, not fatal:
    /// the length prefix says exactly where the next one starts.
    public mutating func next() throws(WireError) -> Message? {
        while true {
            let available = buffer.count - readIndex
            guard available >= 4 else { return needMoreBytes() }

            var length = 0
            for i in 0..<4 { length = (length << 8) | Int(buffer[readIndex + i]) }
            guard length > 0 else { throw .emptyFrame }
            guard length <= maxPayloadLength else { throw .frameTooLarge(length) }
            guard available >= 4 + length else { return needMoreBytes() }

            let start = readIndex + 4
            let payload = Array(buffer[start..<(start + length)])
            readIndex = start + length
            if readIndex == buffer.count {
                buffer.removeAll(keepingCapacity: true)
                readIndex = 0
            }
            do {
                return try Message(payload: payload)
            } catch where error.isSkippable {
                continue
            }
        }
    }

    private mutating func needMoreBytes() -> Message? {
        if readIndex > 0 {
            buffer.removeFirst(readIndex)
            readIndex = 0
        }
        return nil
    }
}
