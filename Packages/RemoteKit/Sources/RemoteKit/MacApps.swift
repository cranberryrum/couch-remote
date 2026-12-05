import Foundation

// The app launcher (protocol 4): the phone asks for the Mac's apps, the Mac sends lists and icons in
// parts (`appData`), and the phone opens, hides or quits one (`appAction`).

/// Phone → Mac.
public enum AppsRequest: Sendable, Equatable {
    /// Send the installed and running apps now, and the running ones again whenever they change.
    case watch
    case stopWatching
    /// Send this app's icon (a PNG).
    case icon(bundleID: String)
}

public enum AppAction: UInt8, Sendable, CaseIterable {
    /// Bring it to the front, opening it first if it isn't running.
    case open = 0
    case hide = 1
    /// Ask it to quit, as ⌘Q would: it can still ask to save.
    case quit = 2
}

public enum AppDataKind: UInt8, Sendable, CaseIterable {
    case running = 0
    case installed = 1
    case icon = 2
}

/// One part of an app list or icon. Like clipboard text, data longer than a frame is cut into
/// parts sent in order and joined by `AppDataAssembler`.
public struct AppDataPart: Sendable, Equatable {
    public var kind: AppDataKind
    public var transferID: UInt32
    public var index: UInt16
    public var count: UInt16
    public var bytes: [UInt8]

    public init(kind: AppDataKind, transferID: UInt32, index: UInt16, count: UInt16, bytes: [UInt8]) {
        self.kind = kind
        self.transferID = transferID
        self.index = index
        self.count = count
        self.bytes = bytes
    }
}

/// An app on the Mac, as the launcher lists it.
public struct MacApp: Sendable, Equatable, Hashable, Identifiable {
    public var bundleID: String
    public var name: String
    /// Frontmost (running lists only).
    public var isActive: Bool
    public var isHidden: Bool

    public var id: String { bundleID }

    public init(bundleID: String, name: String, isActive: Bool = false, isHidden: Bool = false) {
        self.bundleID = bundleID
        self.name = name
        self.isActive = isActive
        self.isHidden = isHidden
    }

    /// `u16 count`, then per app: `u8 flags (1 active, 2 hidden)`, `u8 length` bundle ID, `u8 length` name.
    public static func encodeList(_ apps: [MacApp]) -> [UInt8] {
        let apps = apps.prefix(Int(UInt16.max))
        var bytes: [UInt8] = [UInt8(apps.count >> 8), UInt8(apps.count & 0xFF)]
        for app in apps {
            bytes.append((app.isActive ? 1 : 0) | (app.isHidden ? 2 : 0))
            for text in [Message.truncated(app.bundleID, maxBytes: 255), Message.truncated(app.name, maxBytes: Message.maxAppNameBytes)] {
                let utf8 = Array(text.utf8)
                bytes.append(UInt8(utf8.count))
                bytes += utf8
            }
        }
        return bytes
    }

    /// nil when the bytes aren't a whole list.
    public static func decodeList(_ bytes: [UInt8]) -> [MacApp]? {
        guard bytes.count >= 2 else { return nil }
        let count = Int(bytes[0]) << 8 | Int(bytes[1])
        var index = 2
        func string() -> String? {
            guard index < bytes.count else { return nil }
            let length = Int(bytes[index])
            guard bytes.count - index - 1 >= length else { return nil }
            defer { index += 1 + length }
            return String(decoding: bytes[(index + 1)..<(index + 1 + length)], as: UTF8.self)
        }
        var apps: [MacApp] = []
        apps.reserveCapacity(min(count, 1000))
        for _ in 0..<count {
            guard index < bytes.count else { return nil }
            let flags = bytes[index]
            index += 1
            guard let bundleID = string(), let name = string(), !bundleID.isEmpty else { return nil }
            apps.append(MacApp(bundleID: bundleID, name: name, isActive: flags & 1 != 0, isHidden: flags & 2 != 0))
        }
        return index == bytes.count ? apps : nil
    }
}

/// An app icon: `u8 length` bundle ID, then the PNG.
public enum AppIconData {
    public static func encode(bundleID: String, png: [UInt8]) -> [UInt8] {
        let id = Array(Message.truncated(bundleID, maxBytes: 255).utf8)
        return [UInt8(id.count)] + id + png
    }

    public static func decode(_ bytes: [UInt8]) -> (bundleID: String, png: [UInt8])? {
        guard let length = bytes.first.map(Int.init), length > 0, bytes.count > 1 + length else { return nil }
        return (String(decoding: bytes[1...length], as: UTF8.self), Array(bytes[(1 + length)...]))
    }
}

extension Message {
    public static let maxAppNameBytes = 128
    public static let maxBundleIDBytes = 255
    public static let maxAppDataPartBytes = 1000
    /// An installed-apps list of a few hundred apps is ~20 KB; a 96-pixel icon ~10 KB.
    public static let maxAppDataBytes = 256 * 1024
    public static let maxAppDataParts = (maxAppDataBytes + maxAppDataPartBytes - 1) / maxAppDataPartBytes

    /// The parts that carry `bytes`, or nil when it's over `maxAppDataBytes`.
    public static func appDataMessages(_ kind: AppDataKind, bytes: [UInt8], transferID: UInt32) -> [Message]? {
        guard bytes.count <= maxAppDataBytes else { return nil }
        let chunks = bytes.isEmpty ? [[]] : stride(from: 0, to: bytes.count, by: maxAppDataPartBytes).map {
            Array(bytes[$0..<min($0 + maxAppDataPartBytes, bytes.count)])
        }
        let count = UInt16(chunks.count)
        return chunks.enumerated().map { index, chunk in
            .appData(AppDataPart(kind: kind, transferID: transferID, index: UInt16(index), count: count, bytes: chunk))
        }
    }
}

/// Joins `appData` parts, one transfer per kind at a time (so an icon can't corrupt a list).
public struct AppDataAssembler: Sendable {
    private var parts: [AppDataKind: PartAssembler] = [:]

    public init() {}

    /// The whole data once its last part arrives, otherwise nil.
    public mutating func add(_ part: AppDataPart) -> [UInt8]? {
        parts[part.kind, default: PartAssembler(maxBytes: Message.maxAppDataBytes)]
            .add(transferID: part.transferID, index: part.index, count: part.count, bytes: part.bytes)
    }

    public mutating func reset() { parts = [:] }
}

/// Joins numbered parts sent in order; a part out of place drops the transfer in progress.
struct PartAssembler: Sendable {
    let maxBytes: Int
    private var transferID: UInt32?
    private var count: UInt16 = 0
    private var next: UInt16 = 0
    private var bytes: [UInt8] = []

    init(maxBytes: Int) { self.maxBytes = maxBytes }

    mutating func add(transferID: UInt32, index: UInt16, count: UInt16, bytes part: [UInt8]) -> [UInt8]? {
        if index == 0 {
            reset()
            self.transferID = transferID
            self.count = count
        }
        guard transferID == self.transferID, count == self.count, index == next,
              bytes.count + part.count <= maxBytes else {
            reset()
            return nil
        }
        bytes += part
        next += 1
        guard next == count else { return nil }
        defer { reset() }
        return bytes
    }

    mutating func reset() {
        transferID = nil
        count = 0
        next = 0
        bytes = []
    }
}
