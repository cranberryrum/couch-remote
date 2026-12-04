import Network

/// Bonjour constants shared by the Mac listener and the iPhone client.
public enum Service {
    public static let type = "_couchremote._tcp"

    /// TXT-record key carrying the Mac's stable ID, so a phone can match a discovered
    /// service to a paired Mac without trusting the (changeable, non-unique) name.
    public static let txtMacID = "mid"
    /// TXT-record key carrying the protocol version.
    public static let txtVersion = "v"
    /// TXT-record key carrying the Mac app's version ("0.3.3"). Mac apps up to 0.3.2 don't send it,
    /// which is how the phone recognizes one that can't yet tell you about updates.
    public static let txtAppVersion = "av"
    /// TXT-record key: "1" once the Mac app has the Accessibility permission, "0" until then. Lets a
    /// phone that isn't paired yet show how far setup has got. Mac apps up to 0.3.2 don't send it.
    public static let txtAccessibility = "ax"
    /// TXT-record key: "1" while the Mac is showing a pairing code.
    public static let txtPairing = "pc"
    /// TXT-record key: "1" when the Mac app can pair by 6-digit code. Mac apps up to 0.3.3 don't send it.
    public static let txtCodePairing = "cp"

    /// TCP settings for the control channel: Nagle off so small motion packets leave
    /// immediately, keepalive so a vanished phone is noticed within ~11 s.
    static func makeTCPOptions() -> NWProtocolTCP.Options {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 5
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        return tcp
    }

    /// Parameters for browsing only (no connection is ever made with these).
    public static func makeBrowseParameters() -> NWParameters {
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        return parameters
    }
}
