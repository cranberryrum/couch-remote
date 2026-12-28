import Testing
@testable import RemoteKit

@Suite struct TypedTextTests {
    private func joined(_ pieces: [[UInt16]]) -> String { String(decoding: pieces.flatMap { $0 }, as: UTF16.self) }

    @Test(arguments: ["", "hello", "a longer line that needs several events", "naïve 日本語 👍🏽👍🏽👍🏽👍🏽👍🏽👍🏽👍🏽"])
    func nothingIsLost(_ text: String) {
        let pieces = TypedText.pieces(of: text, maxUnits: 20)
        #expect(joined(pieces) == text)
        #expect(pieces.allSatisfy { (1...20).contains($0.count) })
    }

    @Test func aCharacterThatFitsIsNeverSplit() {
        // 19 letters leave one unit: the emoji (2 units) moves to the next piece whole.
        let pieces = TypedText.pieces(of: String(repeating: "a", count: 19) + "😀", maxUnits: 20)
        #expect(pieces.map(\.count) == [19, 2])
    }

    @Test func aCharacterLongerThanOneEventIsCutBetweenScalars() {
        let long = "a" + String(repeating: "\u{1D165}", count: 15) // one letter, 15 combining marks of 2 units
        #expect(long.count == 1 && long.utf16.count == 31)
        let pieces = TypedText.pieces(of: long, maxUnits: 20)
        #expect(joined(pieces) == long)
        #expect(pieces.allSatisfy { $0.count <= 20 && !(0xD800...0xDBFF).contains($0.last!) })
    }
}

@Suite struct KeySupportTests {
    @Test func newLettersNeedProtocol5() {
        #expect(KeyCode.a.minimumPeerVersion == 5 && KeyCode.z.minimumPeerVersion == 5)
        #expect(KeyCode.v.minimumPeerVersion == 4)
        #expect(KeyCode.c.minimumPeerVersion == 3 && KeyCode.zero.minimumPeerVersion == 3)
    }

    @Test func onlyInputNeedsAccessibility() {
        #expect(Message.media(.playPause).needsAccessibility && Message.key(.v).needsAccessibility && Message.text("a").needsAccessibility)
        #expect(!Message.system(.sleep).needsAccessibility && !Message.openURL("https://a.b").needsAccessibility)
        #expect(!Message.appAction(.open, bundleID: "a.b").needsAccessibility)
    }
}
