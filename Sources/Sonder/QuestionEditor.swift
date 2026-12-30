import SwiftUI
import JournalCore

private struct Draft: Identifiable, Equatable {
    let id = UUID()
    var category: QuestionCategory?
    var text = ""
    var choices = ""
    var followUps = ""

    init(category: QuestionCategory) { self.category = category }
    init(_ q: Question, category: QuestionCategory?) {
        self.category = category
        text = q.text
        choices = q.choices.joined(separator: "\n")
        followUps = q.followUps.joined(separator: "\n")
    }
    var question: Question {
        Question(text: text, choices: choices.components(separatedBy: .newlines),
                 followUps: followUps.components(separatedBy: .newlines))
    }
}

extension QuestionBank {
    /// Unsorted questions first, as the editor lists them.
    fileprivate var drafts: [Draft] {
        let drafts = sections.flatMap { section in section.questions.map { Draft($0, category: section.category) } }
        return drafts.filter { $0.category == nil } + drafts.filter { $0.category != nil }
    }
}

struct QuestionEditor: View {
    @ObservedObject var interview: Interview
    @State private var drafts: [Draft]
    @State private var original: [Draft]
    @State private var others: Int
    @State private var selection: UUID?
    @State private var problem: String?
    @State private var confirmingDiscard = false
    @FocusState private var editingQuestion: Bool

    init(interview: Interview, bank: QuestionBank) {
        self.interview = interview
        let drafts = bank.drafts
        _drafts = State(initialValue: drafts)
        _original = State(initialValue: drafts)
        _others = State(initialValue: interview.otherQuestions)
        _selection = State(initialValue: drafts.first?.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Edit question list").font(.system(size: 22, design: .serif))
                HStack(spacing: 10) {
                    Text("Questions a night that aren't about today")
                    Picker("Questions a night that aren't about today", selection: $others) {
                        ForEach(0...QuestionBank.perNight, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(.top, 6)
                Text(mix).font(.callout).foregroundStyle(.secondary)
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
        .frame(width: 700, height: 580)
        .tint(.ink)
        .confirmationDialog("Discard your changes?", isPresented: $confirmingDiscard) {
            Button("Discard Changes", role: .destructive) { interview.sheet = nil }
            Button("Keep Editing", role: .cancel) {}
        }
    }

    /// What the chosen number means, out of three.
    private var mix: String {
        switch others {
        case 0: return "All three will be Everyday or Quick pick."
        case QuestionBank.perNight: return "All three will be Reflective, Memories, Stories or Big questions."
        case 1: return "One will be Reflective, Memories, Stories or Big questions. The other two will be Everyday and Quick pick."
        default: return "Two will be Reflective, Memories, Stories or Big questions. The other will be Everyday or Quick pick."
        }
    }

    private var list: some View {
        ScrollViewReader { scroller in
            List(selection: $selection) {
                let unsorted = drafts.filter { $0.category == nil }
                if !unsorted.isEmpty {
                    Section("\(QuestionBank.unsorted) (\(unsorted.count))") { rows(unsorted) }
                }
                ForEach(QuestionCategory.allCases, id: \.self) { category in
                    Section {
                        rows(drafts.filter { $0.category == category })
                    } header: {
                        HStack {
                            Text(category.rawValue)
                            Spacer()
                            Button {
                                let new = Draft(category: category)
                                drafts.insert(new, at: 0)
                                selection = new.id
                                editingQuestion = true
                                DispatchQueue.main.async { scroller.scrollTo(new.id, anchor: .center) }
                            } label: { Label("Add", systemImage: "plus") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Add a question to \(category.rawValue)")
                        }
                    }
                }
            }
        }
    }

    private func rows(_ drafts: [Draft]) -> some View {
        ForEach(drafts) { draft in
            Text(draft.text.isEmpty ? "New question" : draft.text)
                .foregroundStyle(draft.text.isEmpty ? .secondary : .primary)
                .lineLimit(2)
                .padding(.vertical, 3)
                .tag(draft.id)
        }
    }

    @ViewBuilder private var detail: some View {
        if let place = drafts.firstIndex(where: { $0.id == selection }) {
            let draft = $drafts[place]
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
                HStack {
                    Text("Category").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    Picker("Category", selection: draft.category) {
                        if draft.wrappedValue.category == nil { Text("Choose one").tag(QuestionCategory?.none) }
                        ForEach(QuestionCategory.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                field("Follow-ups, one per line") { lines(draft.followUps).frame(height: 56) }
                field("Choices to click, one per line (optional)") {
                    lines(draft.choices).frame(height: 78)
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
                drafts = interview.originalQuestions.drafts
                selection = drafts.first?.id
            }
            .help("Nothing changes until you save")
            if let problem { Text(problem).foregroundStyle(.red).lineLimit(2) }
            Spacer()
            Button("Cancel") {
                if drafts == original, others == interview.otherQuestions { interview.sheet = nil } else { confirmingDiscard = true }
            }
            .keyboardShortcut(.cancelAction)
            Button("Save") { save() }
                .keyboardShortcut("s")
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding(16)
    }

    private func delete(_ place: Int) {
        let category = drafts[place].category
        let next = drafts[(place + 1)...].first { $0.category == category }
            ?? drafts[..<place].last { $0.category == category }
        drafts.remove(at: place)
        selection = next?.id
    }

    private func save() {
        let sections = drafts.map { QuestionSection(category: $0.category, questions: [$0.question]) }
        guard let bank = QuestionBank(sections: sections) else {
            problem = "Keep at least one question."
            return
        }
        do {
            try interview.saveQuestions(bank, others: others)
            interview.sheet = nil
        } catch {
            problem = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
