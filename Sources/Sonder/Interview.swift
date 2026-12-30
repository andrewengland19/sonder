import AppKit
import AVFoundation
import JournalCore

/// Tonight's questions and answers, saving them, and looking back at earlier entries.
@MainActor
final class Interview: ObservableObject {
    enum Stage { case asking, finished }
    enum Sheet: String, Identifiable { case questions, feedback; var id: String { rawValue } }

    @Published private(set) var stage = Stage.asking
    @Published private(set) var exchanges: [Exchange] = []
    @Published private(set) var questionIndex = 0
    @Published private(set) var promptIndex = 0
    @Published private(set) var date = Date()
    @Published var notice: String?

    /// The earlier entry on screen, or nil for tonight.
    @Published private(set) var viewing: SavedEntry?
    @Published private(set) var viewingText: String?
    /// Earlier entries, newest first.
    @Published private(set) var pastEntries: [SavedEntry] = []

    @Published var sheet: Sheet?
    /// Which walkthrough step is showing, or nil when it isn't running.
    @Published var walkthroughStep: Int?

    let dictation = Dictation()

    private var store: EntryStore
    private let builtIn: String
    private var bank: QuestionBank?
    /// The question file as it was last read, so a save can tell whether it has changed since.
    private var questionSource: String?
    private var writer: EntryWriter
    private var history: [String: String] = [:]
    private var shown: Set<String> = []
    private var pendingSave: Task<Void, Never>?
    private let voice = AVSpeechSynthesizer()

    init() {
        let chosen = UserDefaults.standard.string(forKey: "journalFolder")
        store = EntryStore(folder: chosen.map { URL(fileURLWithPath: $0) } ?? EntryStore.defaultFolder)
        builtIn = Bundle.main.url(forResource: "questions", withExtension: "md")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        writer = EntryWriter(store: store, date: Date())
        begin()
        _ = Feedback.address
        if !UserDefaults.standard.bool(forKey: "walkthroughSeen") { startWalkthrough() }
    }

    /// Opens today's entry: whatever is already answered, then the questions that remain.
    private func begin(keeping waiting: Set<String> = []) {
        date = Date()
        do {
            let loaded = try store.questionBank(builtIn: builtIn)
            (bank, questionSource) = (loaded.bank, loaded.source)
            notice = loaded.usedFallback
                ? "Your questions file couldn't be read, so tonight uses the built-in questions." : nil
        } catch {
            (bank, questionSource) = (QuestionBank(markdown: builtIn), nil)
            notice = "The journal folder can't be opened: \(error.localizedDescription)"
        }
        writer = EntryWriter(store: store, date: date, bank: bank)
        history = store.history()
        exchanges = writer.restored
        (stage, viewing) = (.asking, nil)
        (questionIndex, promptIndex) = (0, 0)

        let allAnswered = bank?.isFinished(for: writer.day, history: history, others: otherQuestions) ?? false
        if allAnswered { stage = .finished } else { addQuestions(keeping: waiting) }
        // Pick up at the last thing written.
        if let last = writer.restored.indices.last {
            questionIndex = last
            promptIndex = exchanges[last].answers.lastIndex { !$0.isEmpty } ?? 0
        }
        shown = Set(exchanges.map(\.question.text))
        refreshPastEntries()
    }

    private func addQuestions(keeping waiting: Set<String> = []) {
        let more = bank?.questions(for: writer.day, history: history, others: otherQuestions, keeping: waiting) ?? []
        exchanges += more.filter { q in !exchanges.contains { $0.question.text == q.text } }.map { Exchange($0) }
    }

    func answerMore() {
        save()
        exchanges.removeAll(where: \.isEmpty)
        for exchange in exchanges { history[exchange.question.text] = writer.day }
        let next = exchanges.count
        addQuestions()
        shown.formUnion(exchanges.map(\.question.text))
        guard next < exchanges.count else { return }
        (questionIndex, promptIndex, stage) = (next, 0, .asking)
    }

    // MARK: Menu commands

    var folder: URL { store.folder }
    var originalQuestions: QuestionBank { QuestionBank(markdown: builtIn)! }
    var currentQuestions: QuestionBank { bank ?? originalQuestions }

    /// How many of a night's questions aren't about today.
    private(set) var otherQuestions: Int {
        get {
            let chosen = UserDefaults.standard.string(forKey: "otherQuestions").flatMap(Int.init) ?? 1
            return min(max(chosen, 0), QuestionBank.perNight)
        }
        set { UserDefaults.standard.set(newValue, forKey: "otherQuestions") }
    }

    func open(_ sheet: Sheet) {
        endWalkthrough()
        if sheet == .questions { notice = nil }
        leavePrompt()
        if sheet == .questions, !reloadQuestions() { return }
        self.sheet = sheet
    }

    /// The editor must start from the list on disk. Starting from the built-in one because the file
    /// hasn't come back from iCloud would put the person's own questions at risk when they save.
    private func reloadQuestions() -> Bool {
        do {
            let loaded = try store.questionBank(builtIn: builtIn)
            guard loaded.source != nil else {
                notice = "Your question list can't be read yet. If it's in iCloud, it has been asked for, so try again in a minute."
                return false
            }
            (bank, questionSource) = (loaded.bank, loaded.source)
            return true
        } catch {
            notice = "The journal folder can't be opened: \(error.localizedDescription)"
            return false
        }
    }

    /// The tour points at a question's controls, so it starts from tonight's questions if there are any.
    func startWalkthrough() {
        sheet = nil
        if viewing != nil { show(nil) }
        if stage == .finished, !exchanges.isEmpty { goToQuestion(questionIndex) }
        walkthroughStep = 0
    }

    func endWalkthrough() {
        walkthroughStep = nil
        UserDefaults.standard.set(true, forKey: "walkthroughSeen")
    }

    /// Written answers stay as they are. Unanswered questions stay too, if they are still on the list
    /// and fit the number chosen.
    func saveQuestions(_ edited: QuestionBank, others: Int) throws {
        leavePrompt()
        try store.save(edited, replacing: questionSource)
        otherQuestions = others
        begin(keeping: Set(exchanges.filter(\.isEmpty).map(\.question.text)))
    }

    func use(folder: URL) {
        leavePrompt()
        UserDefaults.standard.set(folder.path, forKey: "journalFolder")
        store = EntryStore(folder: folder)
        begin()
    }

    func appBecameActive() {
        startNewDayIfNeeded()
        refreshPastEntries()
    }

    /// The app may be left open overnight. An unfinished sitting keeps its own date.
    private func startNewDayIfNeeded() {
        guard EntryStore.day(Date()) != writer.day, !dictation.isListening, sheet == nil else { return }
        if stage == .finished || exchanges.allSatisfy(\.isEmpty) { begin() }
    }

    // MARK: Current prompt

    var exchange: Exchange { exchanges[questionIndex] }
    var prompt: String { exchange.prompts[promptIndex] }
    var choices: [String] { promptIndex == 0 ? exchange.question.choices : [] }
    var answer: Answer {
        get { exchange.answers[promptIndex] }
        set {
            exchanges[questionIndex].answers[promptIndex] = newValue
            saveSoon()
        }
    }

    /// Typing by hand ends dictation, so the two never fight over the text.
    func typed(_ text: String) {
        guard text != answer.text else { return }
        dictation.stopAndDiscardPending()
        answer.text = text
    }

    func toggle(_ choice: String) {
        var picked = Set(answer.choices)
        if picked.remove(choice) == nil { picked.insert(choice) }
        answer.choices = choices.filter(picked.contains)
    }

    // MARK: Moving around

    var canGoBack: Bool { questionIndex > 0 || promptIndex > 0 }
    var isLastPrompt: Bool { questionIndex == exchanges.count - 1 && promptIndex == exchange.prompts.count - 1 }

    /// Every move saves first and turns the microphone off.
    private func leavePrompt() {
        dictation.stop()
        stopSpeaking()
        save()
    }

    func next() {
        guard walkthroughStep == nil else { return }
        leavePrompt()
        // Skipping a question also skips its follow-ups.
        let skippedQuestion = promptIndex == 0 && answer.isEmpty
        if !skippedQuestion && promptIndex + 1 < exchange.prompts.count {
            promptIndex += 1
        } else if questionIndex + 1 < exchanges.count {
            questionIndex += 1
            promptIndex = 0
        } else {
            stage = .finished
        }
    }

    func back() {
        leavePrompt()
        if promptIndex > 0 {
            promptIndex -= 1
        } else if questionIndex > 0 {
            questionIndex -= 1
            promptIndex = exchange.answers[0].isEmpty ? 0 : exchange.prompts.count - 1
        }
    }

    func goToQuestion(_ index: Int) {
        leavePrompt()
        (questionIndex, promptIndex, stage) = (index, 0, .asking)
    }

    // MARK: Earlier entries

    private func refreshPastEntries() {
        pastEntries = store.entries().filter { $0.file.lastPathComponent != writer.file.lastPathComponent }
    }

    private var viewingIndex: Int? { viewing.flatMap(pastEntries.firstIndex) }
    var canGoEarlier: Bool { (viewingIndex ?? -1) + 1 < pastEntries.count }

    func showEarlier() {
        let index = (viewingIndex ?? -1) + 1
        if index < pastEntries.count { show(pastEntries[index]) }
    }

    func showLater() {
        guard let index = viewingIndex, index > 0 else { return show(nil) }
        show(pastEntries[index - 1])
    }

    /// Nil returns to tonight, exactly where it was left.
    func show(_ entry: SavedEntry?) {
        if viewing == nil { leavePrompt() }
        refreshPastEntries()
        viewing = entry
        viewingText = nil
        guard let entry else { return }
        // An offloaded file can take a while to come back from iCloud, so don't hold up the window.
        Task {
            let text = await Task.detached { entry.read() }.value
            if viewing == entry {
                viewingText = text ?? "This entry is still in iCloud. It has been asked for, so try again in a minute."
            }
        }
    }

    var canSwap: Bool {
        promptIndex == 0 && exchange.isEmpty
            && bank?.alternative(to: exchange.question, avoiding: shown, history: history) != nil
    }

    func swapQuestion() {
        guard let other = bank?.alternative(to: exchange.question, avoiding: shown, history: history) else { return }
        leavePrompt()
        shown.insert(other.text)
        exchanges[questionIndex] = Exchange(other)
    }

    // MARK: Saving

    var entryText: String { writer.markdown(exchanges) }

    private func saveSoon() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Task.isCancelled { self?.save() }
        }
    }

    func save() {
        pendingSave?.cancel()
        do {
            try writer.save(exchanges)
        } catch {
            notice = "This entry couldn't be saved: \(error.localizedDescription)"
        }
    }

    func showFolder() {
        let file = viewing?.file ?? writer.file
        if FileManager.default.fileExists(atPath: file.path) {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } else {
            NSWorkspace.shared.open(store.folder)
        }
    }

    // MARK: Voice

    func speak(_ text: String) {
        dictation.stop()
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Voice.current(chosen: UserDefaults.standard.string(forKey: "voice"))
        voice.speak(utterance)
    }

    func stopSpeaking() { voice.stopSpeaking(at: .immediate) }

    func toggleDictation() {
        if dictation.isListening { return dictation.stop() }
        stopSpeaking()
        notice = nil
        // Words belong to the prompt they were spoken for, even if they arrive after moving on.
        let (question, index, part, day) = (exchange.question, questionIndex, promptIndex, writer.day)
        dictation.start(after: answer.text) { [weak self] text in
            guard let self, day == writer.day, exchanges.indices.contains(index),
                  exchanges[index].question == question else { return }
            exchanges[index].answers[part].text = text
            saveSoon()
        } onProblem: { [weak self] in self?.notice = $0 }
    }
}
