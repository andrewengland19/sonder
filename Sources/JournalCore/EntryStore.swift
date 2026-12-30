import Foundation

/// Journal files on disk: `<folder>/2026/2026-12-22.md`.
public struct EntryStore: Sendable {
    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// iCloud Drive when it is on, otherwise Documents.
    public static var defaultFolder: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let iCloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        let base = FileManager.default.fileExists(atPath: iCloud.path)
            ? iCloud : home.appendingPathComponent("Documents")
        return base.appendingPathComponent("Journal")
    }

    public static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    public static func title(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEEE, MMMM d, yyyy"
        return f.string(from: date)
    }

    /// Every entry on disk, newest first, including any that iCloud has offloaded.
    public func entries() -> [SavedEntry] {
        let fm = FileManager.default
        let years = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return years
            .filter { $0.lastPathComponent.count == 4 && Int($0.lastPathComponent) != nil }
            .flatMap { (try? fm.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            .compactMap(SavedEntry.init)
            .sorted { ($0.day, $0.part) > ($1.day, $1.part) }
    }

    /// The day each question was last asked, read from the headings of recent entries.
    public func history(limit: Int = 200) -> [String: String] {
        var asked: [String: String] = [:]
        for entry in entries().prefix(limit) {
            guard let text = try? String(contentsOf: entry.file, encoding: .utf8) else { continue }
            for line in text.components(separatedBy: .newlines) {
                if let question = line.after("## "), asked[question] == nil { asked[question] = entry.day }
            }
        }
        return asked
    }

    /// The user's own question file, created from the built-in one on first run. An existing file is only
    /// ever read here: updating the app must not change it.
    public func questionBank(builtIn: String) throws -> LoadedQuestions {
        guard let standard = QuestionBank(markdown: builtIn) else { throw CocoaError(.fileReadCorruptFile) }
        let file = folder.appendingPathComponent("questions.md")
        if !Self.exists(file) {
            try Self.makeFolder(folder)
            try builtIn.write(to: file, atomically: true, encoding: .utf8)
            return LoadedQuestions(bank: standard, source: builtIn, usedFallback: false)
        }
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            try? FileManager.default.startDownloadingUbiquitousItem(at: file)
            return LoadedQuestions(bank: standard, source: nil, usedFallback: true)
        }
        let bank = QuestionBank(markdown: text, standard: standard)
        return LoadedQuestions(bank: bank ?? standard, source: text, usedFallback: bank == nil)
    }

    /// Replaces the question file, keeping the previous one as `questions-backup.md`. `source` is the text
    /// the edits began from. If the file no longer matches it, nothing is written.
    public func save(_ bank: QuestionBank, replacing source: String?) throws {
        let file = folder.appendingPathComponent("questions.md")
        try Self.makeFolder(folder)
        if Self.exists(file) {
            guard let source, let onDisk = try? String(contentsOf: file, encoding: .utf8), onDisk == source else {
                throw QuestionListProblem.changedOnDisk
            }
            let previous = try Data(contentsOf: file)
            // The backup is replaced at every save, so the list from before categories gets its own copy.
            let original = folder.appendingPathComponent("questions-before-categories.md")
            if !source.contains("\n## Category:"), !Self.exists(original) {
                try previous.write(to: original, options: .atomic)
            }
            // Copy before replacing, so there is always one good file.
            try previous.write(to: folder.appendingPathComponent("questions-backup.md"), options: .atomic)
        }
        try bank.markdown.write(to: file, atomically: true, encoding: .utf8)
    }

    /// New folders are closed to other accounts on the Mac. Existing ones are left as they are.
    static func makeFolder(_ url: URL) throws {
        if FileManager.default.fileExists(atPath: url.path) { return }
        let parent = url.deletingLastPathComponent()
        if parent.path != url.path { try makeFolder(parent) }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
    }

    /// Before macOS 14, a file iCloud has offloaded is replaced by a hidden `.name.icloud` stand-in.
    static func exists(_ file: URL) -> Bool {
        let standIn = file.deletingLastPathComponent().appendingPathComponent(".\(file.lastPathComponent).icloud")
        return FileManager.default.fileExists(atPath: file.path) || FileManager.default.fileExists(atPath: standIn.path)
    }
}

public struct LoadedQuestions: Sendable {
    public let bank: QuestionBank
    /// The file exactly as it was read, or nil when it exists but couldn't be read.
    public let source: String?
    /// True when the user's copy exists but holds no readable questions.
    public let usedFallback: Bool
}

public enum QuestionListProblem: LocalizedError {
    case changedOnDisk

    public var errorDescription: String? {
        "the list changed since you opened it. Click Cancel, then open it again."
    }
}

/// An entry file: `2026-12-22.md`, or `2026-12-22-2.md` for a second file that day.
public struct SavedEntry: Identifiable, Hashable, Sendable {
    public let file: URL
    public let day: String
    public let part: Int
    public var id: URL { file }

    init?(_ found: URL) {
        var name = found.lastPathComponent
        if name.hasPrefix("."), name.hasSuffix(".icloud") { name = String(name.dropFirst().dropLast(7)) }
        guard name.hasSuffix(".md") else { return nil }
        let stem = name.dropLast(3)
        day = String(stem.prefix(10))
        guard Self.parser.date(from: day) != nil else { return nil }
        let suffix = stem.dropFirst(10)
        guard let part = suffix.isEmpty ? 1 : Int(suffix.dropFirst()), part > 0 else { return nil }
        self.part = part
        file = found.deletingLastPathComponent().appendingPathComponent(name)
    }

    public var date: Date { Self.parser.date(from: day)! }

    /// Nil when the file can't be read yet. For an offloaded file this also asks iCloud to fetch it.
    public func read() -> String? {
        if let text = try? String(contentsOf: file, encoding: .utf8) { return text }
        try? FileManager.default.startDownloadingUbiquitousItem(at: file)
        return nil
    }

    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        f.isLenient = false
        return f
    }()
}

/// One day's writing. It saves repeatedly to a single file, and only ever replaces a file whose
/// contents it has already seen. Anything else on disk is left alone and a new file is used.
public final class EntryWriter {
    public let day: String
    public private(set) var file: URL
    private let title: String
    private var before: String
    private var lastSeen: String?

    /// Answers already in today's file, ready to go back into.
    public private(set) var restored: [Exchange] = []

    /// Pass `bank` to restore today's answers for editing. Every later `save` must then include
    /// `restored`, since those answers are no longer held as fixed text.
    public init(store: EntryStore, date: Date, bank: QuestionBank? = nil) {
        day = EntryStore.day(date)
        title = "# \(EntryStore.title(date))"
        before = title
        file = store.folder.appendingPathComponent(String(day.prefix(4))).appendingPathComponent("\(day).md")
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            lastSeen = text
            if let bank { restored = Self.parse(text, bank: bank) }
            // Only take the file apart if it can be put back exactly. Anything edited by hand
            // into another shape is kept whole, with new answers added beneath.
            if markdown(restored) != text {
                restored = []
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { before = trimmed }
            }
        }
    }

    private static func parse(_ text: String, bank: QuestionBank) -> [Exchange] {
        var blocks: [(heading: String, body: [String])] = []
        for line in text.components(separatedBy: "\n") {
            if let heading = line.after("## ") {
                blocks.append((heading, []))
            } else if !blocks.isEmpty {
                blocks[blocks.count - 1].body.append(line)
            }
        }
        let known = bank.sections.flatMap(\.questions)
        return blocks.map { block in
            Exchange(known.first { $0.text == block.heading } ?? Question(text: block.heading), body: block.body)
        }
    }

    public func markdown(_ exchanges: [Exchange]) -> String {
        ([before] + exchanges.filter { !$0.isEmpty }.map(\.markdown)).joined(separator: "\n\n") + "\n"
    }

    public func save(_ exchanges: [Exchange]) throws {
        // Nothing said and nothing saved yet: don't create an empty entry.
        if lastSeen == nil && exchanges.allSatisfy(\.isEmpty) { return }

        let onDisk = try? String(contentsOf: file, encoding: .utf8)
        if EntryStore.exists(file) && (onDisk == nil || onDisk != lastSeen) {
            before = title
            var n = 2
            let base = file.deletingLastPathComponent()
            repeat {
                file = base.appendingPathComponent("\(day)-\(n).md")
                n += 1
            } while EntryStore.exists(file)
        }
        let text = markdown(exchanges)
        if text == onDisk { return }
        try EntryStore.makeFolder(file.deletingLastPathComponent())
        try text.write(to: file, atomically: true, encoding: .utf8)
        lastSeen = text
    }
}
