/// Splits text into the pieces one synthesized keyboard event can carry.
public enum TypedText {
    /// UTF-16 pieces of at most `maxUnits` each. A character (an emoji sequence, say) stays in one
    /// piece if it fits; one that is longer is cut between its scalars, never inside a surrogate pair.
    public static func pieces(of text: String, maxUnits: Int) -> [[UInt16]] {
        precondition(maxUnits >= 2, "a surrogate pair must fit")
        var pieces: [[UInt16]] = []
        var piece: [UInt16] = []
        func add(_ units: [UInt16]) {
            if piece.count + units.count > maxUnits {
                pieces.append(piece)
                piece = []
            }
            piece += units
        }
        for character in text {
            let units = Array(character.utf16)
            if units.count <= maxUnits {
                add(units)
            } else {
                for scalar in character.unicodeScalars { add(Array(scalar.utf16)) }
            }
        }
        if !piece.isEmpty { pieces.append(piece) }
        return pieces
    }
}
