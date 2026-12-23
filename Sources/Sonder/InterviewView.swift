import SwiftUI
import JournalCore

struct InterviewView: View {
    @ObservedObject var interview: Interview
    @State private var listingEntries = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if let notice = interview.notice {
                Label(notice, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32).padding(.vertical, 10)
                    .background(Color.yellow.opacity(0.15))
            }
            if let entry = interview.viewing {
                PastEntryView(interview: interview).id(entry)
            } else if interview.stage == .finished {
                FinishedView(interview: interview)
            } else if !interview.exchanges.isEmpty {
                PromptView(interview: interview, dictation: interview.dictation)
                    .id("\(interview.exchange.question.text)-\(interview.promptIndex)")
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .overlayPreferenceValue(WalkthroughAnchors.self) { anchors in
            if let step = interview.walkthroughStep {
                WalkthroughOverlay(interview: interview, step: step, anchors: anchors)
            }
        }
        .tint(.ink)
        .sheet(item: $interview.sheet) { sheet in
            switch sheet {
            case .questions: QuestionEditor(interview: interview, bank: interview.currentQuestions)
            case .feedback: FeedbackView(interview: interview)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                arrow("chevron.left", "Earlier entry", enabled: interview.canGoEarlier) { interview.showEarlier() }
                Button { listingEntries = true } label: {
                    Text(dateLabel).font(.system(size: 15, weight: .medium)).frame(height: 28).contentShape(Rectangle())
                }
                .disabled(interview.pastEntries.isEmpty)
                .help("Choose an entry")
                .popover(isPresented: $listingEntries, arrowEdge: .bottom) { entryList }
                arrow("chevron.right", "Later entry", enabled: interview.viewing != nil) { interview.showLater() }
            }
            .walkthroughTarget(.date)
            Spacer()
            if interview.viewing == nil, interview.stage == .asking { questionNumbers.walkthroughTarget(.numbers) }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 26)
        .padding(.vertical, 12)
    }

    private func arrow(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : 0.25)
        }
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }

    private var dateLabel: String {
        guard let entry = interview.viewing else {
            return interview.date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        }
        return label(entry)
    }

    private func label(_ entry: SavedEntry) -> String {
        entry.date.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
            + (entry.part > 1 ? " (\(entry.part))" : "")
    }

    private var entryList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                row("Tonight", selected: interview.viewing == nil) { interview.show(nil) }
                Divider().padding(.vertical, 4)
                ForEach(interview.pastEntries) { entry in
                    row(label(entry), selected: interview.viewing == entry) { interview.show(entry) }
                }
            }
            .padding(10)
        }
        .frame(width: 290, height: min(360, CGFloat(interview.pastEntries.count + 1) * Self.rowHeight + 32))
    }

    private static let rowHeight: CGFloat = 30

    private func row(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            listingEntries = false
            action()
        } label: {
            HStack {
                Text(title).font(.system(size: 14))
                Spacer()
                if selected { Image(systemName: "checkmark") }
            }
            .padding(.horizontal, 8)
            .frame(height: Self.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// One button per question, so any of tonight's answers can be reached directly.
    private var questionNumbers: some View {
        HStack(spacing: 8) {
            Text("Question").font(.system(size: 14)).foregroundStyle(.secondary)
            ForEach(interview.exchanges.indices, id: \.self) { i in
                let current = i == interview.questionIndex
                let answered = !interview.exchanges[i].isEmpty
                Button { interview.goToQuestion(i) } label: {
                    Text("\(i + 1)")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 26, height: 26)
                        .foregroundStyle(current ? Color(nsColor: .textBackgroundColor) : .primary)
                        .background(Circle().fill(current ? Color.ink : answered ? Color.ink.opacity(0.18) : .clear))
                        .overlay(Circle().strokeBorder(current || answered ? .clear : Color.secondary.opacity(0.45)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(interview.exchanges[i].question.text)
                .accessibilityLabel("Question \(i + 1), \(answered ? "answered" : "not answered")")
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
    }
}

private struct PromptView: View {
    @ObservedObject var interview: Interview
    @ObservedObject var dictation: Dictation
    @FocusState private var writing: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if interview.promptIndex > 0 { earlierAnswer }

                    Text(interview.prompt)
                        .font(.system(size: 30, weight: .regular, design: .serif))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    VStack(alignment: .leading, spacing: 22) {
                        if !interview.choices.isEmpty { choices }
                        editor
                    }
                    .walkthroughTarget(.answer)
                    voiceButtons.walkthroughTarget(.voice)
                }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
            }
            Divider()
            footer
        }
        .onAppear { writing = true }
    }

    private var earlierAnswer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(interview.exchange.question.text).font(.system(size: 14, weight: .medium))
            Text(interview.exchange.answers[0].markdown)
                .font(.system(size: 14))
                .lineLimit(3)
        }
        .foregroundStyle(.secondary)
        .padding(.leading, 14)
        .overlay(alignment: .leading) { Rectangle().fill(Color.ink.opacity(0.35)).frame(width: 2) }
    }

    private var choices: some View {
        FlowLayout(spacing: 10) {
            ForEach(interview.choices, id: \.self) { choice in
                let picked = interview.answer.choices.contains(choice)
                Button { interview.toggle(choice) } label: {
                    Text(choice)
                        .font(.system(size: 16))
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .foregroundStyle(picked ? Color(nsColor: .textBackgroundColor) : .primary)
                        .background(Capsule().fill(picked ? Color.ink : .clear))
                        .overlay(Capsule().strokeBorder(picked ? Color.clear : Color.secondary.opacity(0.45)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            if interview.answer.text.isEmpty {
                Text(interview.choices.isEmpty ? "Type or dictate your answer" : "Add anything else, if you like")
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
            }
            TextEditor(text: Binding(get: { interview.answer.text }, set: interview.typed))
                .scrollContentBackground(.hidden)
                .focused($writing)
                .accessibilityLabel("Your answer")
        }
        .font(.system(size: 18))
        .lineSpacing(5)
        .padding(12)
        .frame(height: interview.choices.isEmpty ? 200 : 120)
        .overlay(RoundedRectangle(cornerRadius: 8)
            .strokeBorder(writing ? Color.ink : Color.secondary.opacity(0.35), lineWidth: writing ? 1.5 : 1))
    }

    private var voiceButtons: some View {
        HStack(spacing: 12) {
            if dictation.isListening {
                Button { interview.toggleDictation() } label: { Label("Stop dictating", systemImage: "stop.fill") }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
            } else {
                Button { interview.toggleDictation() } label: { Label("Dictate", systemImage: "mic") }
            }
            Button { interview.speak(interview.prompt) } label: { Label("Read aloud", systemImage: "speaker.wave.2") }
            if dictation.isListening { Text("Listening").foregroundStyle(.secondary) }
        }
        .controlSize(.large)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if interview.canGoBack { Button("Back") { interview.back() } }
            Spacer()
            HStack(spacing: 12) {
                if interview.canSwap { Button("Different question") { interview.swapQuestion() } }
                Button(nextLabel) { interview.next() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .help("Command-Return")
            }
            .walkthroughTarget(.footer)
        }
        .controlSize(.large)
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
    }

    private var nextLabel: String {
        if interview.answer.isEmpty { return interview.isLastPrompt ? "Skip and finish" : "Skip" }
        return interview.isLastPrompt ? "Finish" : "Next"
    }
}

private struct FinishedView: View {
    @ObservedObject var interview: Interview

    var body: some View {
        VStack(spacing: 0) {
            EntryText(markdown: interview.entryText)
            Divider()
            HStack(spacing: 12) {
                if !interview.exchanges.isEmpty {
                    Button("Back to questions") { interview.goToQuestion(interview.questionIndex) }
                }
                Button("Show in Finder") { interview.showFolder() }
                Spacer()
                Button("Answer more questions") { interview.answerMore() }
                Button("Done") { NSApp.terminate(nil) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .padding(.horizontal, 32)
            .padding(.vertical, 16)
        }
    }
}

private struct PastEntryView: View {
    @ObservedObject var interview: Interview

    var body: some View {
        VStack(spacing: 0) {
            if let text = interview.viewingText {
                EntryText(markdown: text)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack(spacing: 12) {
                Button("Show in Finder") { interview.showFolder() }
                Spacer()
                Button("Back to tonight") { interview.show(nil) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .padding(.horizontal, 32)
            .padding(.vertical, 16)
        }
    }
}

/// An entry laid out for reading.
private struct EntryText: View {
    let markdown: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(markdown.components(separatedBy: "\n\n").enumerated()), id: \.offset) {
                    paragraph($0.element.trimmingCharacters(in: .newlines))
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func paragraph(_ text: String) -> some View {
        if text.hasPrefix("## ") {
            Text(text.dropFirst(3)).font(.system(size: 20, design: .serif)).padding(.top, 14)
        } else if text.hasPrefix("# ") {
            Text(text.dropFirst(2)).font(.system(size: 28, design: .serif))
        } else if text.hasPrefix("**"), text.hasSuffix("**"), text.count > 4 {
            Text(text.dropFirst(2).dropLast(2)).font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary)
        } else {
            Text(text).font(.system(size: 17)).lineSpacing(4)
        }
    }
}

/// Lays choices out left to right, wrapping onto new lines.
private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        return CGSize(width: width, height: place(subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
        var points: [CGPoint] = []
        var (x, y, rowHeight) = (CGFloat(0), CGFloat(0), CGFloat(0))
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { (x, y, rowHeight) = (0, y + rowHeight + spacing, 0) }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (points, y + rowHeight)
    }
}

extension Color {
    /// Dark blue on light backgrounds, pale blue on dark ones.
    static let ink = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(red: 0.56, green: 0.72, blue: 0.90, alpha: 1)
            : NSColor(red: 0.13, green: 0.27, blue: 0.45, alpha: 1)
    })
}
