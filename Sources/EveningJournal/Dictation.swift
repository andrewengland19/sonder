import AVFoundation
import Speech
import JournalCore

/// Listens to the microphone between `start` and `stop`, and at no other time.
///
/// macOS's own dictation isn't used because an app can't reliably end it: it switches itself
/// back on when a text box regains focus.
@MainActor
final class Dictation: ObservableObject {
    @Published private(set) var isListening = false

    private let engine = AVAudioEngine()
    private let sink = AudioSink()
    private var recognizer: SFSpeechRecognizer?
    private var transcript = Transcript(after: "")
    private var tasks: [SFSpeechRecognitionTask] = []
    private var session = 0
    private var lastHeard = Date()
    private var passageStart = Date()
    private var clock: Timer?
    private var deviceChange: NSObjectProtocol?
    private var onText: (String) -> Void = { _ in }
    private var onProblem: (String) -> Void = { _ in }

    /// `onText` receives the whole contents of the text box each time more is heard.
    func start(after typed: String, onText: @escaping (String) -> Void, onProblem: @escaping (String) -> Void) {
        guard !isListening else { return }
        session += 1
        let current = session
        isListening = true
        transcript = Transcript(after: typed)
        tasks = []
        (self.onText, self.onProblem) = (onText, onProblem)
        Task {
            let allowed = await Self.askPermission()
            // Stopped while the permission question was on screen.
            guard current == session, isListening else { return }
            guard allowed else {
                return fail("Dictation needs permission. Turn on Evening Journal in System Settings > Privacy & Security, under both Microphone and Speech Recognition.")
            }
            listen()
        }
    }

    func stop() {
        guard isListening else { return }
        isListening = false
        clock?.invalidate()
        if let deviceChange { NotificationCenter.default.removeObserver(deviceChange) }
        deviceChange = nil
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        // The last few words may still arrive after this.
        sink.finish()
    }

    /// Stops and ignores anything still on its way, for when the user edits by hand.
    func stopAndDiscardPending() {
        stop()
        session += 1
        tasks.forEach { $0.cancel() }
    }

    private func fail(_ message: String) {
        stop()
        onProblem(message)
    }

    private func listen() {
        recognizer = SFSpeechRecognizer()
        guard let recognizer, recognizer.isAvailable else {
            return fail("Dictation isn't available right now. Check the internet connection and try again.")
        }
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return fail("No microphone was found.") }

        beginPassage(recognizer)
        Self.tap(engine.inputNode, format: format, into: sink)
        do {
            engine.prepare()
            try engine.start()
        } catch {
            return fail("The microphone couldn't be started: \(error.localizedDescription)")
        }
        deviceChange = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
        lastHeard = Date()
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard isListening, let recognizer else { return }
        if Date().timeIntervalSince(lastHeard) > 60 { return stop() }
        // Apple ends online requests at one minute, so move to a new one first.
        if !recognizer.supportsOnDeviceRecognition, Date().timeIntervalSince(passageStart) > 50 {
            beginPassage(recognizer)
        }
    }

    private func beginPassage(_ recognizer: SFSpeechRecognizer) {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        let passage = transcript.beginPassage()
        let current = session
        passageStart = Date()
        sink.use(request)
        tasks.append(recognizer.recognitionTask(with: request) { [weak self] result, error in
            let guess = result?.bestTranscription.formattedString
            let ended = result?.isFinal == true || error != nil
            let problem = error?.localizedDescription
            DispatchQueue.main.async {
                self?.received(guess, passage: passage, ended: ended, problem: problem, session: current)
            }
        })
    }

    private func received(_ guess: String?, passage: Int, ended: Bool, problem: String?, session current: Int) {
        guard current == session else { return }
        if let guess, !guess.isEmpty {
            lastHeard = Date()
            transcript.update(passage, with: guess)
            onText(transcript.text)
        }
        // A request can end by itself after a silence. Carry on unless it failed straight away.
        guard ended, isListening, passage == transcript.latestPassage, let recognizer else { return }
        if let problem, Date().timeIntervalSince(passageStart) < 2 {
            fail("Dictation stopped: \(problem)")
        } else {
            beginPassage(recognizer)
        }
    }

    // These run off the main thread, so they are kept out of the main actor.

    private nonisolated static func tap(_ input: AVAudioInputNode, format: AVAudioFormat, into sink: AudioSink) {
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in sink.append(buffer) }
    }

    private nonisolated static func askPermission() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { return false }
        return await withCheckedContinuation { done in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
    }
}

/// Hands microphone audio to whichever request is current.
private final class AudioSink: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func use(_ next: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock(); defer { lock.unlock() }
        request?.endAudio()
        request = next
    }
    func finish() { use(nil) }
    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        request?.append(buffer)
    }
}
