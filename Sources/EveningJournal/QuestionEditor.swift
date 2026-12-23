import SwiftUI
import JournalCore

private struct Draft: Identifiable, Equatable {
    let id = UUID()
    var text = ""
    var choices = ""
    var followUps = ""

    init() {}
    init(_ q: Question) {
        text = q.text
        choices = q.choices.joined(separator: "\n")
        followUps = q.followUps.joined(separator: "\n")
    }
    var question: Question {
        Question(text: text, choices: choices.components(separatedBy: .newlines),
                 followUps: followUps.components(separatedBy: .newlines))
    }
}

private struct DraftGroup: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var drafts: [Draft]

    static func groups(_ bank: QuestionBank) -> [DraftGroup] {
        bank.sections.map { DraftGroup(name: $0.name, drafts: $0.questions.map(Draft.init)) }
    }
}

struct QuestionEditor: View {
    @ObservedObject var interview: Interview
    @State private var groups: [DraftGroup]
    @State private var original: [DraftGroup]
    @State private var selection: UUID?
    @State private var problem: String?
    @State private var confirmingDiscard = false
    @FocusState private var editingQuestion: Bool

    init(interview: Interview, bank: QuestionBank) {
        self.interview = interview
        let groups = DraftGroup.groups(bank)
        _groups = State(initialValue: groups)
        _original = State(initialValue: groups)
        _selection = State(initialValue: groups.first?.drafts.first?.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Edit question list").font(.system(size: 22, design: .serif))
                Text("Every night you get one question from each group. Click one to change it.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 14)
            Divider()
            HStack(spacing: 0) {
                list.frame(width: 300)
                Divider()
                detail.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .frame(width: 700, height: 560)
        .tint(.ink)
        .confirmationDialog("Discard your changes?", isPresented: $confirmingDiscard) {
            Button("Discard Changes", role: .destructive) { interview.sheet = nil }
            Button("Keep Editing", role: .cancel) {}
        }
    }

    private var list: some View {
        ScrollViewReader { scroller in
            List(selection: $selection) {
                ForEach($groups) { $group in
                    Section {
                        ForEach(group.drafts) { draft in
                            Text(draft.text.isEmpty ? "New question" : draft.text)
                                .foregroundStyle(draft.text.isEmpty ? .secondary : .primary)
                                .lineLimit(2)
                                .padding(.vertical, 3)
                                .tag(draft.id)
                        }
                    } header: {
                        HStack {
                            Text(group.name)
                            Spacer()
                            Button {
                                let new = Draft()
                                group.drafts.insert(new, at: 0)
                                selection = new.id
                                editingQuestion = true
                                DispatchQueue.main.async { scroller.scrollTo(new.id, anchor: .center) }
                            } label: { Label("Add", systemImage: "plus") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Add a question to \(group.name)")
                        }
                    }
                }
            }
        }
    }

    /// Where the selected question lives.
    private var place: (group: Int, draft: Int)? {
        for g in groups.indices {
            if let d = groups[g].drafts.firstIndex(where: { $0.id == selection }) { return (g, d) }
        }
        return nil
    }

    @ViewBuilder private var detail: some View {
        if let place {
            let draft = $groups[place.group].drafts[place.draft]
            VStack(alignment: .leading, spacing: 14) {
                field("Question") {
                    TextField("What would you like to be asked?", text: draft.text, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .lineLimit(2, reservesSpace: true)
                        .focused($editingQuestion)
                        .padding(8)
                        .background(box)
                }
                field("Follow-ups, one per line") { lines(draft.followUps).frame(height: 78) }
                field("Choices to click, one per line (optional)") {
                    lines(draft.choices).frame(height: 118)
                }
                Spacer(minLength: 0)
                Button(role: .destructive) { delete(place) } label: { Label("Delete question", systemImage: "trash") }
            }
            .padding(20)
            .id(selection)
        } else {
            Text("Choose a question on the left, or add a new one.").foregroundStyle(.secondary)
        }
    }

    private func field(_ label: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            content().accessibilityLabel(label)
        }
    }

    private func lines(_ text: Binding<String>) -> some View {
        TextEditor(text: text)
            .font(.system(size: 14))
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(box)
    }

    private var box: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color(nsColor: .textBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.35)))
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button("Restore original questions") {
                groups = DraftGroup.groups(interview.originalQuestions)
                selection = groups.first?.drafts.first?.id
            }
            .help("Nothing changes until you save")
            if let problem { Text(problem).foregroundStyle(.red).lineLimit(2) }
            Spacer()
            Button("Cancel") {
                if groups == original { interview.sheet = nil } else { confirmingDiscard = true }
            }
            .keyboardShortcut(.cancelAction)
            Button("Save") { save() }
                .keyboardShortcut("s")
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding(16)
    }

    private func delete(_ place: (group: Int, draft: Int)) {
        groups[place.group].drafts.remove(at: place.draft)
        let left = groups[place.group].drafts
        selection = left.isEmpty ? nil : left[min(place.draft, left.count - 1)].id
    }

    private func save() {
        let sections = groups.map { QuestionSection(name: $0.name, questions: $0.drafts.map(\.question)) }
        guard let bank = QuestionBank(sections: sections) else {
            problem = "Keep at least one question."
            return
        }
        do {
            try interview.saveQuestions(bank)
            interview.sheet = nil
        } catch {
            problem = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
