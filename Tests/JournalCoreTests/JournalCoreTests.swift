import CryptoKit
import XCTest
@testable import JournalCore

final class JournalCoreTests: XCTestCase {
    var folder: URL!
    var store: EntryStore { EntryStore(folder: folder) }
    let date = Date(timeIntervalSince1970: 1_798_000_000)
    let builtIn = try! String(contentsOf: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("../../Resources/questions.md").standardized, encoding: .utf8)

    /// The starting list as version 1.0 wrote it, in its three groups.
    let list10 = try! String(contentsOf: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("questions-1.0.md"), encoding: .utf8)
    var questionFile: URL { folder.appendingPathComponent("questions.md") }

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func exchange(_ q: String, _ a: String) -> Exchange {
        var e = Exchange(Question(text: q, followUps: ["Why?"]))
        e.answers[0].text = a
        return e
    }
    func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    func testBuiltInQuestions() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        XCTAssertEqual(bank.sections.map(\.category), QuestionCategory.allCases)
        XCTAssertTrue(bank.sections[1].questions.allSatisfy { $0.choices.count >= 2 })
        let all = bank.sections.flatMap(\.questions)
        XCTAssertTrue(all.allSatisfy { !$0.followUps.isEmpty })
        XCTAssertEqual(Set(all.map(\.text)).count, all.count)
    }

    // MARK: Tonight's mix

    /// Answers every question for `nights` nights and returns what was asked.
    func ask(_ bank: QuestionBank, nights: Int, others: Int) throws -> [[Question]] {
        try (0..<nights).map { night in
            let when = Calendar.current.date(byAdding: .day, value: night, to: date)!
            let day = EntryStore.day(when)
            let asked = bank.questions(for: day, history: store.history(), others: others)
            try EntryWriter(store: store, date: when).save(asked.map { exchange($0.text, "x") })
            XCTAssertTrue(bank.isFinished(for: day, history: store.history(), others: others))
            return asked
        }
    }
    func texts(_ bank: QuestionBank, _ matches: (QuestionCategory?) -> Bool) -> Set<String> {
        Set(bank.sections.filter { matches($0.category) }.flatMap(\.questions).map(\.text))
    }

    func testSixtyNightsHaveTheChosenMixAndDontRepeatEarly() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        let other = texts(bank) { !$0!.isAboutToday }
        for others in 0...3 {
            let nights = try ask(bank, nights: 60, others: others)
            for night in nights {
                XCTAssertEqual(Set(night.map(\.text)).count, 3)
                XCTAssertEqual(night.filter { other.contains($0.text) }.count, others)
            }
            let asked = nights.flatMap { $0 }.map(\.text).filter(other.contains)
            if others == 1 { XCTAssertEqual(Set(asked.prefix(other.count)), other) }
            tearDown()
        }
    }

    func testUsualNightIsOneEverydayOneQuickPickAndOneOther() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        let nights = try ask(bank, nights: 60, others: 1)
        for (slot, category) in [QuestionCategory.everyday, .quickPick].enumerated() {
            let all = texts(bank) { $0 == category }
            let asked = nights.map { $0[slot].text }
            for start in stride(from: 0, through: 60 - all.count, by: all.count) {
                XCTAssertEqual(Set(asked[start..<start + all.count]), all)
            }
        }
    }

    func testUnsortedQuestionsAreAskedInPlaceOfEverydayOnes() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn + "\n## Mine\n### My own one?\n### My own two?\n"))
        let mine = texts(bank) { $0 == nil }
        let other = texts(bank) { $0.map { !$0.isAboutToday } ?? false }
        let nights = try ask(bank, nights: 14, others: 1)
        XCTAssertTrue(mine.isSubset(of: nights.flatMap { $0 }.map(\.text)))
        for night in nights {
            XCTAssertEqual(night.count, 3)
            XCTAssertEqual(night.filter { other.contains($0.text) }.count, 1)
        }
    }

    func testShortListsFillInFromWhatThereIs() throws {
        func count(_ markdown: String, _ others: Int) throws -> Int {
            try XCTUnwrap(QuestionBank(markdown: markdown)).questions(for: "2026-12-29", history: [:], others: others).count
        }
        let today = "## Category: Everyday\n### a\n### b\n### c\n### d\n"
        let memories = "## Category: Memories\n### e\n### f\n### g\n### h\n"
        for others in 0...3 {
            XCTAssertEqual(try count(today, others), 3)
            XCTAssertEqual(try count(memories, others), 3)
            XCTAssertEqual(try count("## Category: Stories\n### only", others), 1)
            XCTAssertEqual(try count("## Category: Everyday\n### a\n## Category: Stories\n### b", others), 2)
        }
        let repeated = try XCTUnwrap(QuestionBank(markdown: today + "## Mine\n### a\n"))
        XCTAssertFalse(repeated.isFinished(for: "2026-12-29", history: ["a": "2026-12-29", "b": "2026-12-29"], others: 0))
    }

    func testInterruptedEveningAsksOnlyWhatRemains() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        let day = EntryStore.day(date)
        let first = bank.questions(for: day, history: [:], others: 1)
        for answered in first {
            let rest = bank.questions(for: day, history: [answered.text: day], others: 1)
            XCTAssertEqual(rest.count, 2)
            let categories = Set((rest + [answered]).map { q in bank.sections.first { $0.questions.contains(q) }!.category! })
            XCTAssertTrue(categories.isSuperset(of: [.everyday, .quickPick]))
            XCTAssertEqual(categories.count, 3)
        }
        let all = Dictionary(uniqueKeysWithValues: first.map { ($0.text, day) })
        XCTAssertTrue(bank.isFinished(for: day, history: all, others: 1))
        let more = bank.questions(for: day, history: all, others: 1)
        XCTAssertEqual(more.count, 3)
        XCTAssertTrue(Set(more.map(\.text)).isDisjoint(with: all.keys))
    }

    func testChangingTheNumberPartwayNeverAsksMoreThanThree() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        let day = EntryStore.day(date)
        let memory = try XCTUnwrap(texts(bank) { $0 == .memories }.first)
        let everyday = try XCTUnwrap(texts(bank) { $0 == .everyday }.first)
        for others in 0...3 {
            XCTAssertEqual(bank.questions(for: day, history: [memory: day], others: others).count, 2)
            XCTAssertEqual(bank.questions(for: day, history: [memory: day, everyday: day], others: others).count, 1)
        }
    }

    func testEditingTheListKeepsQuestionsOnScreen() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        for _ in 0..<20 {
            let waiting = Set(bank.questions(for: "2026-12-29", history: [:], others: 1).map(\.text))
            let again = bank.questions(for: "2026-12-29", history: [:], others: 1, keeping: waiting)
            XCTAssertEqual(Set(again.map(\.text)), waiting)
            let more = bank.questions(for: "2026-12-29", history: [:], others: 2, keeping: waiting)
            XCTAssertEqual(waiting.intersection(more.map(\.text)).count, 2)
        }
    }

    func testSwappingKeepsTheMixAndRunsOut() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: """
            ## Category: Everyday
            ### one
            ### two
            ## Category: Quick pick
            ### three
            ## Category: Memories
            ### four
            ## Category: Stories
            ### five
            ## Mine
            ### six
            """))
        func swaps(_ text: String) -> Set<String> {
            var shown: Set = [text]
            let question = bank.sections.flatMap(\.questions).first { $0.text == text }!
            while let next = bank.alternative(to: question, avoiding: shown, history: [:]) { shown.insert(next.text) }
            return shown.subtracting([text])
        }
        XCTAssertEqual(swaps("one"), ["two", "six"])
        XCTAssertEqual(swaps("six"), ["one", "two"])
        XCTAssertEqual(swaps("three"), [])
        XCTAssertEqual(swaps("four"), ["five"])
    }

    // MARK: Lists from before categories

    /// A 1.0 list with a question of the user's own in each group, and one default question they adjusted.
    var personalList10: String {
        list10
            .replacingOccurrences(of: "## Everyday\n", with: "## Everyday\n\n### Did the dog behave?\n- What did he do?\n")
            .replacingOccurrences(of: "## Quick pick\n", with: "## Quick pick\n\n### Coffee or tea?\n- [ ] Coffee\n- [ ] Tea\n")
            .replacingOccurrences(of: "## Deeper\n", with: "## Deeper\n\n### Who sat next to you in third grade?\n")
            .replacingOccurrences(of: "- What did it teach you?", with: "- Who was the boss?")
            + "\n## By hand\n\n### What is in the garden?\n"
    }

    func testDefaultQuestionsFrom10AreSortedAndOwnQuestionsAreNot() throws {
        let standard = try XCTUnwrap(QuestionBank(markdown: builtIn))
        XCTAssertEqual(QuestionBank(markdown: list10, standard: standard)?.sections.map { Set($0.questions.map(\.text)) },
                       standard.sections.map { Set($0.questions.map(\.text)) })
        let mine = try XCTUnwrap(QuestionBank(markdown: personalList10, standard: standard))
        XCTAssertEqual(mine.sections.last?.category, nil)
        XCTAssertEqual(mine.sections.last?.questions, [
            Question(text: "Did the dog behave?", followUps: ["What did he do?"]),
            Question(text: "Coffee or tea?", choices: ["Coffee", "Tea"]),
            Question(text: "Who sat next to you in third grade?"),
            Question(text: "What is in the garden?"),
        ])
        let memories = try XCTUnwrap(mine.sections.first { $0.category == .memories })
        XCTAssertTrue(memories.questions.contains(Question(text: "What was your first job like?", followUps: ["Who was the boss?"])))
    }

    func testOpeningA10ListNeverChangesIt() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let bytes = Data(personalList10.utf8)
        try bytes.write(to: questionFile)
        for _ in 0..<2 { XCTAssertFalse(try store.questionBank(builtIn: builtIn).usedFallback) }
        XCTAssertEqual(try Data(contentsOf: questionFile), bytes)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["questions.md"])
    }

    func testSavingA10ListKeepsEveryQuestionAndTheOriginalFile() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try personalList10.write(to: questionFile, atomically: true, encoding: .utf8)
        func all(_ bank: QuestionBank) -> [Question] { bank.sections.flatMap(\.questions).sorted { $0.text < $1.text } }
        let loaded = try store.questionBank(builtIn: builtIn)
        XCTAssertEqual(all(loaded.bank), all(try XCTUnwrap(QuestionBank(markdown: personalList10))))

        // Sort one question and move a default one. Both choices must last, and the rest still need sorting.
        var sections = loaded.bank.sections
        let dog = sections[sections.count - 1].questions.removeFirst()
        sections[0].questions.append(dog)
        let moved = sections[0].questions.removeFirst()
        sections[2].questions.append(moved)
        try store.save(try XCTUnwrap(QuestionBank(sections: sections)), replacing: loaded.source)

        let again = try store.questionBank(builtIn: builtIn)
        XCTAssertEqual(all(again.bank), all(loaded.bank))
        XCTAssertTrue(again.bank.sections[0].questions.contains(dog))
        XCTAssertTrue(again.bank.sections[2].questions.contains(moved))
        XCTAssertEqual(again.bank.sections.last?.questions.count, 3)

        try store.save(again.bank, replacing: again.source)
        let original = folder.appendingPathComponent("questions-before-categories.md")
        XCTAssertEqual(try read(original), personalList10)
        XCTAssertEqual(try read(folder.appendingPathComponent("questions-backup.md")), again.source)
    }

    func testQuestionListChangedElsewhereIsNotReplaced() throws {
        let loaded = try store.questionBank(builtIn: builtIn)
        try list10.write(to: questionFile, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try store.save(loaded.bank, replacing: loaded.source))
        XCTAssertEqual(try read(questionFile), list10)

        // Not readable, so what's in it is unknown.
        let bytes = Data([0xFF, 0xFE, 0xFF, 0x00, 0xD8])
        try bytes.write(to: questionFile)
        let unreadable = try store.questionBank(builtIn: builtIn)
        XCTAssertNil(unreadable.source)
        XCTAssertThrowsError(try store.save(unreadable.bank, replacing: unreadable.source))
        XCTAssertEqual(try Data(contentsOf: questionFile), bytes)

        // Offloaded by iCloud.
        try FileManager.default.removeItem(at: questionFile)
        try Data().write(to: folder.appendingPathComponent(".questions.md.icloud"))
        let offloaded = try store.questionBank(builtIn: builtIn)
        XCTAssertNil(offloaded.source)
        XCTAssertThrowsError(try store.save(offloaded.bank, replacing: offloaded.source))
        XCTAssertFalse(FileManager.default.fileExists(atPath: questionFile.path))
    }

    func testMarkdownFormat() throws {
        var e = exchange("How was it?", " Good.\n")
        e.answers[0].choices = ["Calm", "Fun"]
        e.answers[1].text = "Sun"
        let w = EntryWriter(store: store, date: date)
        try w.save([e])
        XCTAssertEqual(try read(w.file),
            "# \(EntryStore.title(date))\n\n## How was it?\n\nCalm, Fun\n\nGood.\n\n**Why?**\n\nSun\n")
        XCTAssertTrue(w.file.path.hasSuffix("/\(w.day.prefix(4))/\(w.day).md"))
    }

    func testNewFoldersArePrivate() throws {
        let w = EntryWriter(store: store, date: date)
        try w.save([exchange("Q", "a")])
        for url in [folder!, w.file.deletingLastPathComponent()] {
            let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            XCTAssertEqual(mode, 0o700)
        }
    }

    func testNothingSaidCreatesNoFile() throws {
        let w = EntryWriter(store: store, date: date)
        try w.save([exchange("Q", "  ")])
        XCTAssertFalse(FileManager.default.fileExists(atPath: w.file.path))
    }

    func testSecondSittingAddsToTheSameFile() throws {
        try EntryWriter(store: store, date: date).save([exchange("One", "a")])
        let w = EntryWriter(store: store, date: date)
        try w.save([exchange("Two", "b")])
        try w.save([exchange("Two", "b, edited")])
        let text = try read(w.file)
        XCTAssertTrue(text.contains("## One\n\na\n\n## Two\n\nb, edited\n"))
        XCTAssertEqual(text.components(separatedBy: "## Two").count, 2)
    }

    func testFileChangedElsewhereIsNotOverwritten() throws {
        let w = EntryWriter(store: store, date: date)
        try w.save([exchange("One", "a")])
        let original = w.file
        try "edited elsewhere".write(to: original, atomically: true, encoding: .utf8)
        try w.save([exchange("One", "a more")])
        XCTAssertEqual(try read(original), "edited elsewhere")
        XCTAssertTrue(w.file.lastPathComponent.hasSuffix("-2.md"))
        XCTAssertTrue(try read(w.file).contains("a more"))
    }

    func testUnreadableAndOffloadedFilesAreNotOverwritten() throws {
        let probe = EntryWriter(store: store, date: date).file
        let dir = probe.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let bytes = Data([0xFF, 0xFE, 0xFF, 0x00, 0xD8])
        try bytes.write(to: probe)
        let w = EntryWriter(store: store, date: date)
        try w.save([exchange("One", "a")])
        XCTAssertEqual(try Data(contentsOf: probe), bytes)
        XCTAssertNotEqual(w.file, probe)

        try FileManager.default.removeItem(at: probe)
        try FileManager.default.removeItem(at: w.file)
        try Data().write(to: dir.appendingPathComponent(".\(probe.lastPathComponent).icloud"))
        let w2 = EntryWriter(store: store, date: date)
        try w2.save([exchange("One", "a")])
        XCTAssertFalse(FileManager.default.fileExists(atPath: probe.path))
        XCTAssertTrue(w2.file.lastPathComponent.hasSuffix("-2.md"))
    }

    func testQuestionFileIsCreatedThenRespected() throws {
        XCTAssertFalse(try store.questionBank(builtIn: builtIn).usedFallback)
        let file = folder.appendingPathComponent("questions.md")
        try "## Mine\n### Only this?".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertEqual(try store.questionBank(builtIn: builtIn).bank.sections,
                       [QuestionSection(category: nil, questions: [Question(text: "Only this?")])])
        try "oops".write(to: file, atomically: true, encoding: .utf8)
        let result = try store.questionBank(builtIn: builtIn)
        XCTAssertTrue(result.usedFallback)
        XCTAssertEqual(result.bank, QuestionBank(markdown: builtIn))
        XCTAssertEqual(try read(file), "oops")
    }

    // MARK: Going back into today's answers

    func testReopeningRestoresAnswersExactly() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        var first = Exchange(bank.sections[0].questions[0])
        first.answers[0].text = "Line one\nline two\n\nSecond paragraph"
        first.answers[2].text = "Yes"
        var second = Exchange(bank.sections[1].questions[0])
        second.answers[0].choices = ["Calm", "Fun"]
        second.answers[0].text = "Mostly"
        var third = Exchange(bank.sections[1].questions[1])
        third.answers[0].choices = [bank.sections[1].questions[1].choices[0]]
        try EntryWriter(store: store, date: date, bank: bank).save([first, second, third])

        let again = EntryWriter(store: store, date: date, bank: bank)
        XCTAssertEqual(again.restored, [first, second, third])

        var changed = again.restored
        changed[0].answers[0].text = "Changed"
        try again.save(changed)
        XCTAssertEqual(EntryWriter(store: store, date: date, bank: bank).restored, changed)
        XCTAssertEqual(store.entries().count, 1)
    }

    func testHandEditedEntryIsKeptWhole() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        let w = EntryWriter(store: store, date: date, bank: bank)
        try w.save([exchange("One", "a")])
        let edited = "Notes before the title\n\n" + (try read(w.file)) + "\n\n\nA line added by hand"
        try edited.write(to: w.file, atomically: true, encoding: .utf8)
        let again = EntryWriter(store: store, date: date, bank: bank)
        XCTAssertTrue(again.restored.isEmpty)
        try again.save([exchange("Two", "b")])
        XCTAssertTrue(try read(again.file).hasPrefix(edited))
        XCTAssertTrue(try read(again.file).contains("## Two"))
    }

    // MARK: Past entries

    func testEntriesAreListedNewestFirstIncludingOffloaded() throws {
        let year = folder.appendingPathComponent("2026")
        try FileManager.default.createDirectory(at: year, withIntermediateDirectories: true)
        for name in ["2026-12-20.md", "2026-12-21.md", "2026-12-21-2.md", ".2026-12-19.md.icloud",
                     "notes.md", "2026-13-45.md", ".DS_Store", "2026-12-18.txt"] {
            try "x".write(to: year.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        try "x".write(to: folder.appendingPathComponent("questions.md"), atomically: true, encoding: .utf8)
        let found = store.entries()
        XCTAssertEqual(found.map(\.file.lastPathComponent),
            ["2026-12-21-2.md", "2026-12-21.md", "2026-12-20.md", "2026-12-19.md"])
        XCTAssertEqual(found.map(\.part), [2, 1, 1, 1])
        XCTAssertEqual(found[1].read(), "x")
        XCTAssertNil(found[3].read())
    }

    // MARK: Dictation text

    func testTranscriptRevisesAndKeepsTypedText() {
        var t = Transcript(after: "Typed.")
        XCTAssertEqual(t.text, "Typed.")
        let p = t.beginPassage()
        t.update(p, with: "I went")
        t.update(p, with: "I want to the store")
        t.update(p, with: "")
        XCTAssertEqual(t.text, "Typed. I want to the store")
        let q = t.beginPassage()
        t.update(q, with: "then home")
        t.update(p, with: "I went to the store.")
        XCTAssertEqual(t.text, "Typed. I went to the store. then home")
    }

    func testTranscriptSurvivesRecognizerStartingOver() {
        var t = Transcript(after: "")
        let p = t.beginPassage()
        t.update(p, with: "Tom called around lunch today")
        t.update(p, with: "He")
        t.update(p, with: "He found the canoe")
        XCTAssertEqual(t.text, "Tom called around lunch today He found the canoe")
    }

    // MARK: Editing the question list

    func testQuestionListSurvivesSavingAndReloading() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        XCTAssertEqual(bank.markdown, builtIn)
        XCTAssertEqual(QuestionBank(markdown: bank.markdown), bank)
        var sections = bank.sections
        sections[0].questions.append(Question(text: " New\nquestion? ", choices: ["", "Yes", "Yes"], followUps: [" Why? ", ""]))
        sections[0].questions.append(Question(text: "   "))
        sections[2].questions.append(sections[0].questions[0])
        let edited = try XCTUnwrap(QuestionBank(sections: sections))
        XCTAssertEqual(edited.sections[0].questions.last, Question(text: "New question?", choices: ["Yes"], followUps: ["Why?"]))
        XCTAssertEqual(edited.sections[2], bank.sections[2])
        XCTAssertEqual(QuestionBank(markdown: edited.markdown), edited)
    }

    func testListCannotBeEmptied() {
        XCTAssertNil(QuestionBank(sections: []))
        XCTAssertNil(QuestionBank(sections: [QuestionSection(category: .everyday, questions: [Question(text: " ")])]))
    }

    func testSavingQuestionsKeepsABackup() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "my notes".write(to: folder.appendingPathComponent("questions.md"), atomically: true, encoding: .utf8)
        let bank = try XCTUnwrap(QuestionBank(sections: [QuestionSection(category: .everyday, questions: [Question(text: "One?")])]))
        try store.save(bank, replacing: "my notes")
        XCTAssertEqual(try read(folder.appendingPathComponent("questions-backup.md")), "my notes")
        XCTAssertEqual(try store.questionBank(builtIn: builtIn).bank, bank)
        XCTAssertTrue(store.entries().isEmpty)
    }

    // MARK: Updates

    /// Makes a stand-in app holding only an Info.plist and a marker file.
    func fakeApp(_ dir: String, version: String, id: String = "test.app", needs: String = "13.0") throws -> URL {
        let app = folder.appendingPathComponent("\(dir)/Test.app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "LSMinimumSystemVersion": needs]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        try version.write(to: app.appendingPathComponent("Contents/marker"), atomically: true, encoding: .utf8)
        return app
    }

    func testUpdatesInstallOnlyWhenEverythingChecksOut() throws {
        let key = Curve25519.Signing.PrivateKey()
        let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
        let installed = try fakeApp("installed", version: "1.9")
        var n = 0

        func attempt(_ version: String, id: String = "test.app", needs: String = "13.0",
                     signer: Curve25519.Signing.PrivateKey? = nil, damaged: Bool = false) throws {
            n += 1
            let new = try fakeApp("new\(n)", version: version, id: id, needs: needs)
            let zip = folder.appendingPathComponent("\(n).zip")
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-c", "-k", "--keepParent", new.path, zip.path]
            try p.run(); p.waitUntilExit()
            var data = try Data(contentsOf: zip)
            let signature = try (signer ?? key).signature(for: data).base64EncodedString()
            if damaged { data.append(0); try data.write(to: zip) }
            try AppUpdate.install(archive: zip, signature: signature, publicKey: publicKey, over: installed,
                                  macOS: OperatingSystemVersion(majorVersion: 13, minorVersion: 6, patchVersion: 0))
        }
        func refused(_ problem: UpdateProblem, _ body: () throws -> Void, line: UInt = #line) throws {
            XCTAssertThrowsError(try body(), line: line) { XCTAssertEqual($0 as? UpdateProblem, problem, line: line) }
            XCTAssertEqual(try read(installed.appendingPathComponent("Contents/marker")), "1.9", line: line)
        }
        try refused(.notSigned) { try attempt("2.0", signer: Curve25519.Signing.PrivateKey()) }
        try refused(.notSigned) { try attempt("2.0", damaged: true) }
        try refused(.wrongApp) { try attempt("2.0", id: "other.app") }
        try refused(.notNewer) { try attempt("1.9") }
        try refused(.notNewer) { try attempt("1.8") }
        try refused(.needsNewerMac("14.0")) { try attempt("2.0", needs: "14.0") }

        let parent = installed.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent)
        try refused(.cantReplace) { try attempt("2.0") }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent)

        try attempt("1.10")
        XCTAssertEqual(try read(installed.appendingPathComponent("Contents/marker")), "1.10")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: parent), ["Test.app"])
    }
}
