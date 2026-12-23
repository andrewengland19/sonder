import Foundation

public struct Question: Equatable, Sendable {
    public var text: String
    public var choices: [String] = []
    public var followUps: [String] = []

    public init(text: String, choices: [String] = [], followUps: [String] = []) {
        (self.text, self.choices, self.followUps) = (text, choices, followUps)
    }
}

public struct QuestionSection: Equatable, Sendable {
    public var name: String
    public var questions: [Question] = []

    public init(name: String, questions: [Question] = []) {
        (self.name, self.questions) = (name, questions)
    }
}

/// The questions in `questions.md`. One question is asked from each section per night.
public struct QuestionBank: Equatable, Sendable {
    public var sections: [QuestionSection]

    /// Returns nil when the text holds no questions, so callers can fall back to the built-in copy.
    public init?(markdown: String) {
        var sections: [QuestionSection] = []
        for rawLine in markdown.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if let text = line.after("### ") {
                guard !sections.isEmpty else { continue }
                sections[sections.count - 1].questions.append(Question(text: text))
            } else if let text = line.after("## ") {
                sections.append(QuestionSection(name: text))
            } else if let s = sections.indices.last, let q = sections[s].questions.indices.last {
                if let text = line.after("- [ ] ") {
                    sections[s].questions[q].choices.append(text)
                } else if let text = line.after("- ") {
                    sections[s].questions[q].followUps.append(text)
                }
            }
        }
        self.sections = sections.filter { !$0.questions.isEmpty }
        if self.sections.isEmpty { return nil }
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
        self.sections = sections.compactMap { section in
            let questions = section.questions
                .map { Question(text: tidy($0.text), choices: tidy($0.choices), followUps: tidy($0.followUps)) }
                .filter { !$0.text.isEmpty && asked.insert($0.text).inserted }
            return questions.isEmpty ? nil : QuestionSection(name: tidy(section.name), questions: questions)
        }
        if self.sections.isEmpty { return nil }
    }

    /// The contents of `questions.md`.
    public var markdown: String {
        var lines = [
            "# Questions", "",
            "Each night the app asks one question from every section below.",
            "The easiest way to change this list is Evening Journal > Edit Question List.", "",
            "- `##` starts a section",
            "- `###` starts a question",
            "- `- [ ]` is a choice you can click",
            "- A plain `-` is a follow-up, asked after the question is answered",
        ]
        for section in sections {
            lines += ["", "## \(section.name)"]
            for question in section.questions {
                lines += ["", "### \(question.text)"]
                lines += question.choices.map { "- [ ] \($0)" }
                lines += question.followUps.map { "- \($0)" }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// One question per section. Sections already answered today are left out, so an
    /// interrupted evening picks up where it stopped; once all are answered, all are offered again.
    public func questions(for day: String, history: [String: String]) -> [Question] {
        let open = sections.filter { section in
            !section.questions.contains { history[$0.text] == day }
        }
        return (open.isEmpty ? sections : open).compactMap {
            Self.leastRecent($0.questions, history: history)
        }
    }

    /// Another question from the same section, avoiding those already shown.
    public func alternative(to question: Question, avoiding shown: Set<String>, history: [String: String]) -> Question? {
        guard let section = sections.first(where: { $0.questions.contains(question) }) else { return nil }
        return Self.leastRecent(section.questions.filter { !shown.contains($0.text) }, history: history)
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
