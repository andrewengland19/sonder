/// Builds the text shown while someone is dictating.
///
/// The recognizer keeps revising its guess at the current passage. Some macOS versions also
/// start over with an empty guess after a pause, which must not erase what was already heard.
public struct Transcript: Equatable, Sendable {
    private let typed: String
    private var passages: [[String]] = []

    /// `typed` is what the text box held when dictation began.
    public init(after typed: String) { self.typed = typed }

    /// Starts a new passage and returns its number.
    public mutating func beginPassage() -> Int {
        passages.append([""])
        return passages.count - 1
    }

    public mutating func update(_ passage: Int, with guess: String) {
        guard !guess.isEmpty else { return }
        let last = passages[passage].count - 1
        if Self.startsOver(from: passages[passage][last], to: guess) {
            passages[passage].append(guess)
        } else {
            passages[passage][last] = guess
        }
    }

    public var latestPassage: Int { passages.count - 1 }

    public var text: String {
        let spoken = passages.flatMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        if spoken.isEmpty { return typed }
        let gap = typed.isEmpty || typed.last!.isWhitespace ? "" : " "
        return typed + gap + spoken
    }

    /// A revision keeps most of its words. A fresh start is much shorter and shares almost none.
    private static func startsOver(from old: String, to new: String) -> Bool {
        func words(_ s: String) -> [String] {
            s.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
        }
        let (before, after) = (words(old), words(new))
        guard before.count >= 3, after.count * 2 <= before.count else { return false }
        let same = zip(before, after).filter { $0 == $1 }.count
        return same * 2 < after.count
    }
}
