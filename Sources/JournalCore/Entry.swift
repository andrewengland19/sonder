import Foundation

public struct Answer: Equatable, Sendable {
    public var choices: [String] = []
    public var text = ""

    public init(choices: [String] = [], text: String = "") {
        self.choices = choices
        self.text = text
    }

    public var isEmpty: Bool { markdown.isEmpty }

    public var markdown: String {
        [choices.joined(separator: ", "), text.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }
}

/// A question, its follow-ups, and what was said.
public struct Exchange: Equatable, Sendable {
    public let question: Question
    public var prompts: [String]
    public var answers: [Answer]

    public init(_ question: Question) {
        self.question = question
        prompts = [question.text] + question.followUps
        answers = Array(repeating: Answer(), count: prompts.count)
    }

    /// Rebuilds an exchange from a saved entry. `body` is everything under the question's heading.
    init(_ question: Question, body: [String]) {
        self.init(question)
        var texts: [(prompt: String, lines: [String])] = [(question.text, [])]
        for line in body {
            if line.count > 4, line.hasPrefix("**"), line.hasSuffix("**") {
                texts.append((String(line.dropFirst(2).dropLast(2)), []))
            } else {
                texts[texts.count - 1].lines.append(line)
            }
        }
        for (i, item) in texts.enumerated() {
            var paragraphs = item.lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: "\n\n")
            var answer = Answer()
            let picked = paragraphs[0].components(separatedBy: ", ")
            if i == 0, !question.choices.isEmpty, picked.allSatisfy(question.choices.contains) {
                answer.choices = picked
                paragraphs.removeFirst()
            }
            answer.text = paragraphs.joined(separator: "\n\n")
            if let known = prompts.firstIndex(of: item.prompt) {
                answers[known] = answer
            } else {
                prompts.append(item.prompt)
                answers.append(answer)
            }
        }
    }

    public var isEmpty: Bool { answers.allSatisfy(\.isEmpty) }

    public var markdown: String {
        var parts = ["## \(question.text)"]
        if !answers[0].isEmpty { parts.append(answers[0].markdown) }
        for (prompt, answer) in zip(prompts, answers).dropFirst() where !answer.isEmpty {
            parts.append("**\(prompt)**")
            parts.append(answer.markdown)
        }
        return parts.joined(separator: "\n\n")
    }
}
