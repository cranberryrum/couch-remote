import CoreAudio
import OSLog
import RemoteKit

/// The Mac's sound outputs, for the phone's "Sound Output" menu: lists them and switches the one
/// sound plays through, the same as choosing it in Control Center's Sound menu.
///
/// While the phone is connected it also watches for changes (headphones plugged in, AirPods
/// connecting, another app switching output) and sends the new list.
final class SoundOutputs {
    /// Sends the list to the phone.
    var onChange: ([SoundOutput]) -> Void = { _ in }

    private let log = Logger(subsystem: "com.adityakolte.couchremote.mac", category: "sound")
    private var watching = false
    private var pending: Task<Void, Never>?
    private lazy var listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.changed() }
    }

    private static let watched = [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice]

    func handle(_ command: SoundCommand) {
        switch command {
        case .list:
            startWatching()
            onChange(Self.list())
        case .select(let id):
            select(id)
            onChange(Self.list())
        }
    }

    /// The phone went away.
    func stop() {
        pending?.cancel()
        guard watching else { return }
        watching = false
        for selector in Self.watched {
            var address = Self.address(selector)
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        }
    }

    private func startWatching() {
        guard !watching else { return }
        watching = true
        for selector in Self.watched {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        }
    }

    /// Changes come in bursts (a device appearing changes the list and the default); send once.
    private func changed() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, self.watching else { return }
            self.onChange(Self.list())
        }
    }

    private func select(_ id: UInt32) {
        guard Self.list().contains(where: { $0.id == id }) else { return log.error("No sound output \(id)") }
        var device = AudioDeviceID(id)
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                                UInt32(MemoryLayout<AudioDeviceID>.size), &device)
        if status != noErr { log.error("Couldn't switch sound output: \(status)") }
    }

    // MARK: Core Audio

    /// Every device that can play sound and isn't hidden, current first, then by name.
    static func list() -> [SoundOutput] {
        let current: AudioDeviceID = value(kAudioHardwarePropertyDefaultOutputDevice, of: AudioObjectID(kAudioObjectSystemObject)) ?? 0
        let outputs = deviceIDs().compactMap { id -> SoundOutput? in
            guard hasOutput(id), (value(kAudioDevicePropertyIsHidden, of: id) as UInt32?) != 1 else { return nil }
            let transport: UInt32 = value(kAudioDevicePropertyTransportType, of: id) ?? 0
            // Aggregate and multi-output devices are plumbing set up by other apps.
            guard transport != kAudioDeviceTransportTypeAggregate, transport != kAudioDeviceTransportTypeAutoAggregate else { return nil }
            return SoundOutput(id: id, name: name(id), kind: kind(id, transport: transport), isCurrent: id == current)
        }
        return outputs
            .sorted { ($0.isCurrent ? 0 : 1, $0.name.localizedLowercase) < ($1.isCurrent ? 0 : 1, $1.name.localizedLowercase) }
            .prefix(Message.maxSoundOutputs)
            .map { $0 }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func value<T>(_ selector: AudioObjectPropertySelector, of object: AudioObjectID,
                                 scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> T? {
        var address = address(selector, scope: scope)
        guard AudioObjectHasProperty(object, &address) else { return nil }
        var size = UInt32(MemoryLayout<T>.size)
        let pointer = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<T>.alignment)
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer) == noErr else { return nil }
        return pointer.load(as: T.self)
    }

    private static func deviceIDs() -> [AudioDeviceID] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func name(_ id: AudioDeviceID) -> String {
        var address = address(kAudioObjectPropertyName)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var name: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let name else { return "Sound output" }
        return name.takeRetainedValue() as String
    }

    /// For the built-in device, the jack in use tells speakers from headphones.
    private static func kind(_ id: AudioDeviceID, transport: UInt32) -> SoundOutput.Kind {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn:
            let source: UInt32? = value(kAudioDevicePropertyDataSource, of: id, scope: kAudioObjectPropertyScopeOutput)
            return source == fourCC("hdpn") ? .headphones : .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return .bluetooth
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return .display
        case kAudioDeviceTransportTypeAirPlay: return .airPlay
        case kAudioDeviceTransportTypeUSB: return .usb
        default: return .other
        }
    }

    private static func fourCC(_ code: String) -> UInt32 {
        code.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }
}
