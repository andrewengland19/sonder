import Foundation

public struct Question: Equatable, Sendable {
    public var text: String
    public var choices: [String] = []
    public var followUps: [String] = []

    public init(text: String, choices: [String] = [], followUps: [String] = []) {
        (self.text, self.choices, self.followUps) = (text, choices, followUps)
    }
}

/// What a question is about. The names are shown in the app and written in `questions.md`.
public enum QuestionCategory: String, CaseIterable, Sendable {
    case everyday = "Everyday"
    case quickPick = "Quick pick"
    case reflective = "Reflective"
    case memories = "Memories"
    case stories = "Stories"
    case bigQuestions = "Big questions"

    public var isAboutToday: Bool { self == .everyday || self == .quickPick }
}

public struct QuestionSection: Equatable, Sendable {
    /// Nil until someone chooses a category for these questions.
    public var category: QuestionCategory?
    public var questions: [Question] = []

    public init(category: QuestionCategory?, questions: [Question] = []) {
        (self.category, self.questions) = (category, questions)
    }

    /// Unsorted questions take turns with the everyday ones, so they are still asked.
    var slot: QuestionCategory { category ?? .everyday }
}

/// The questions in `questions.md`, with one section for each category in use.
public struct QuestionBank: Equatable, Sendable {
    public static let perNight = 3
    public static let unsorted = "Needs a category"
    private static let prefix = "Category:"

    public let sections: [QuestionSection]

    /// Returns nil when the text holds no questions, so callers can fall back to the built-in copy.
    ///
    /// Only a `## Category:` heading says what a question is. Version 1.0 had plain headings, and its
    /// "Everyday" may hold questions nobody has sorted. Under those, a question worded like one in
    /// `standard` takes its category, and any other is left unsorted.
    public init?(markdown: String, standard: QuestionBank? = nil) {
        var found: [(category: QuestionCategory?, question: Question)] = []
        var heading: QuestionCategory?
        var inSection = false
        for rawLine in markdown.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if let text = line.after("### ") {
                guard inSection else { continue }
                found.append((heading ?? standard?.category(of: text), Question(text: text)))
            } else if let text = line.after("## ") {
                inSection = true
                heading = text.after(Self.prefix).flatMap { name in
                    QuestionCategory.allCases.first { $0.rawValue.lowercased() == name.lowercased() }
                }
            } else if let q = found.indices.last {
                if let text = line.after("- [ ] ") {
                    found[q].question.choices.append(text)
                } else if let text = line.after("- ") {
                    found[q].question.followUps.append(text)
                }
            }
        }
        if found.isEmpty { return nil }
        sections = Self.grouped(found)
    }

    /// Returns nil when nothing usable is left after dropping blanks and repeated questions.
    public init?(sections: [QuestionSection]) {
        func tidy(_ s: String) -> String {
            s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        func tidy(_ list: [String]) -> [String] {
            var seen: Set<String> = []
            return list.map { tidy($0) }.filter { !$0.isEmpty && seen.insert($0).inserted }
        }
        var asked: Set<String> = []
        let kept = sections.flatMap { section in
            section.questions
                .map { Question(text: tidy($0.text), choices: tidy($0.choices), followUps: tidy($0.followUps)) }
                .filter { !$0.text.isEmpty && asked.insert($0.text).inserted }
                .map { (section.category, $0) }
        }
        if kept.isEmpty { return nil }
        self.sections = Self.grouped(kept)
    }

    /// Categories in their usual order, then anything unsorted.
    private static func grouped(_ questions: [(category: QuestionCategory?, question: Question)]) -> [QuestionSection] {
        (QuestionCategory.allCases + [nil]).compactMap { category in
            let own = questions.filter { $0.category == category }.map(\.question)
            return own.isEmpty ? nil : QuestionSection(category: category, questions: own)
        }
    }

    private func category(of text: String) -> QuestionCategory? {
        sections.first { $0.questions.contains { $0.text == text } }?.category
    }

    /// The contents of `questions.md`.
    public var markdown: String {
        var lines = [
            "# Questions", "",
            "Each night the app asks three questions, mixed from the categories below.",
            "The easiest way to change this list is Sonder > Edit Question List.", "",
            "- `## Category:` starts a category",
            "- `###` starts a question",
            "- `- [ ]` is a choice you can click",
            "- A plain `-` is a follow-up, asked after the question is answered",
        ]
        for section in sections {
            lines += ["", "## " + (section.category.map { "\(Self.prefix) \($0.rawValue)" } ?? Self.unsorted)]
            for question in section.questions {
                lines += ["", "### \(question.text)"]
                lines += question.choices.map { "- [ ] \($0)" }
                lines += question.followUps.map { "- \($0)" }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: Choosing tonight's questions

    private typealias Candidate = (slot: QuestionCategory, question: Question)

    /// Every question once, even if a file edited by hand repeats one.
    private var candidates: [Candidate] {
        var seen: Set<String> = []
        return sections.flatMap { section in section.questions.map { (section.slot, $0) } }
            .filter { seen.insert($0.question.text).inserted }
    }

    /// How many of each kind are still to come. When one kind runs short, the other makes up the number.
    private func remaining(_ day: String, _ history: [String: String], _ others: Int) -> (today: Int, others: Int) {
        let today = candidates.filter(\.slot.isAboutToday)
        let other = candidates.filter { !$0.slot.isAboutToday }
        let wanted = min(max(others, 0), Self.perNight, other.count)
        let todayShare = min(Self.perNight - wanted, today.count)
        let otherShare = min(Self.perNight - todayShare, other.count)

        let answeredToday = today.filter { history[$0.question.text] == day }.count
        let answeredOther = other.filter { history[$0.question.text] == day }.count
        let left = max(0, todayShare + otherShare - answeredToday - answeredOther)
        let otherLeft = min(max(0, otherShare - answeredOther), left)
        return (left - otherLeft, otherLeft)
    }

    /// Whether tonight's questions have all been answered.
    public func isFinished(for day: String, history: [String: String], others: Int) -> Bool {
        remaining(day, history, others) == (0, 0)
    }

    /// Tonight's questions, `others` of them not about today. Those already answered today count, so an
    /// interrupted evening picks up where it stopped; once all are answered, a fresh set is offered.
    /// Questions in `keeping` are preferred, so changing the list doesn't disturb the ones on screen.
    public func questions(for day: String, history: [String: String], others: Int,
                          keeping: Set<String> = []) -> [Question] {
        let startingOver = isFinished(for: day, history: history, others: others)
        let owed = remaining(day, startingOver ? [:] : history, others)
        let done = candidates.filter { !startingOver && history[$0.question.text] == day }
        var picked: [Candidate] = []

        func pick(_ count: Int, aboutToday: Bool) {
            for _ in 0..<count {
                let taken = Set((done + picked).map(\.question.text))
                var pool = candidates.filter { $0.slot.isAboutToday == aboutToday && !taken.contains($0.question.text) }
                let waiting = pool.filter { keeping.contains($0.question.text) }
                if !waiting.isEmpty { pool = waiting }
                // Spread the evening across categories.
                func used(_ slot: QuestionCategory) -> Int { (done + picked).filter { $0.slot == slot }.count }
                let fewest = pool.map { used($0.slot) }.min()
                pool = pool.filter { used($0.slot) == fewest }
                guard let question = Self.leastRecent(pool.map(\.question), history: history),
                      let choice = pool.first(where: { $0.question == question }) else { return }
                picked.append(choice)
            }
        }
        pick(owed.today, aboutToday: true)
        pick(owed.others, aboutToday: false)
        return QuestionCategory.allCases.flatMap { slot in picked.filter { $0.slot == slot }.map(\.question) }
    }

    /// Another question to ask instead, avoiding those already shown. Everyday questions and quick picks
    /// swap with their own kind. The rest swap with each other, so tonight's mix stays as chosen.
    public func alternative(to question: Question, avoiding shown: Set<String>, history: [String: String]) -> Question? {
        guard let slot = candidates.first(where: { $0.question == question })?.slot else { return nil }
        let pool = candidates.filter {
            (slot.isAboutToday ? $0.slot == slot : !$0.slot.isAboutToday) && !shown.contains($0.question.text)
        }
        return Self.leastRecent(pool.map(\.question), history: history)
    }

    /// Never-asked questions first, then the longest ago. Days are `yyyy-MM-dd`, so they sort as text.
    private static func leastRecent(_ questions: [Question], history: [String: String]) -> Question? {
        let oldest = questions.map { history[$0.text] ?? "" }.min()
        return questions.filter { (history[$0.text] ?? "") == oldest }.randomElement()
    }
}

extension String {
    func after(_ prefix: String) -> String? {
        guard hasPrefix(prefix) else { return nil }
        let rest = dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : rest
    }
}
