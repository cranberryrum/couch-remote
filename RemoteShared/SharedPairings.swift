import Foundation
import RemoteKit

/// The pairing data the app shares with its extensions (Control Center controls, Shortcuts, the
/// share sheet): this iPhone's device ID, the paired Macs and their keys, and the Mac used last.
/// It lives in a Keychain access group every target lists under keychain-access-groups, readable
/// after first unlock, never synced or backed up.
nonisolated enum SharedPairings {
    static let accessGroup = "5PYDBJJN92.com.adityakolte.couchremote.shared"
    static let service = "com.adityakolte.couchremote.ios"
    static let deviceIDAccount = "deviceID"
    static let macsAccount = "pairedMacs"
    static let lastMacAccount = "lastMac"
    static let proUntilAccount = "proUntil"

    static var store: KeychainSecretStore { KeychainSecretStore(service: service, accessGroup: accessGroup) }

    static func pairedMacs() -> [PairedMac] {
        store.read(macsAccount).flatMap { try? JSONDecoder().decode([PairedMac].self, from: $0) } ?? []
    }

    static func deviceID() -> UUID? {
        store.read(deviceIDAccount).flatMap { String(data: $0, encoding: .utf8) }.flatMap(UUID.init)
    }

    static func lastMacID() -> UUID? {
        store.read(lastMacAccount).flatMap { String(data: $0, encoding: .utf8) }.flatMap(UUID.init)
    }

    static func setLastMac(_ id: UUID) {
        guard lastMacID() != id else { return }
        try? store.write(Data(id.uuidString.utf8), account: lastMacAccount)
    }

    /// The Mac a control or shortcut means when it doesn't name one: the last one used, else the
    /// first paired.
    static func defaultMac() -> PairedMac? {
        let macs = pairedMacs()
        return lastMacID().flatMap { id in macs.first { $0.macID == id } } ?? macs.first
    }

    /// Until when Pro is unlocked, written by the app whenever it changes, for the widgets: far
    /// future for a purchase, the trial's end during the trial, the past on the free plan.
    static func proUntil() -> Date {
        store.read(proUntilAccount).flatMap { String(data: $0, encoding: .utf8) }.flatMap(Double.init)
            .map(Date.init(timeIntervalSince1970:)) ?? .distantPast
    }

    static func setProUntil(_ date: Date) {
        let value = Data(String(date.timeIntervalSince1970).utf8)
        guard store.read(proUntilAccount) != value else { return }
        try? store.write(value, account: proUntilAccount)
    }
}
