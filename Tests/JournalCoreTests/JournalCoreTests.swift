import CryptoKit
import XCTest
@testable import JournalCore

final class JournalCoreTests: XCTestCase {
    var folder: URL!
    var store: EntryStore { EntryStore(folder: folder) }
    let date = Date(timeIntervalSince1970: 1_798_000_000)
    let builtIn = try! String(contentsOf: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("../../Resources/questions.md").standardized, encoding: .utf8)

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
        XCTAssertEqual(bank.sections.map(\.name), ["Everyday", "Quick pick", "Deeper"])
        XCTAssertTrue(bank.sections[1].questions.allSatisfy { $0.choices.count >= 2 })
        let all = bank.sections.flatMap(\.questions)
        XCTAssertTrue(all.allSatisfy { !$0.followUps.isEmpty })
        XCTAssertEqual(Set(all.map(\.text)).count, all.count)
    }

    func testSixtyNightsNeverRepeatUntilSectionIsUsedUp() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        var seen: [[String]] = bank.sections.map { _ in [] }
        for night in 0..<60 {
            let when = Calendar.current.date(byAdding: .day, value: night, to: date)!
            let asked = bank.questions(for: EntryStore.day(when), history: store.history())
            XCTAssertEqual(asked.count, 3)
            try EntryWriter(store: store, date: when).save(asked.map { exchange($0.text, "x") })
            for (i, q) in asked.enumerated() { seen[i].append(q.text) }
        }
        for (i, section) in bank.sections.enumerated() {
            let n = section.questions.count
            for start in stride(from: 0, to: 60 - n, by: n) {
                XCTAssertEqual(Set(seen[i][start..<start + n]).count, n)
            }
        }
    }

    func testInterruptedEveningAsksOnlyRemainingSections() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: builtIn))
        let day = EntryStore.day(date)
        let first = bank.sections[0].questions[0].text
        XCTAssertEqual(bank.questions(for: day, history: [first: day]).count, 2)
    }

    func testAlternativeStaysInSectionAndRunsOut() throws {
        let bank = try XCTUnwrap(QuestionBank(markdown: "## A\n### one\n### two\n## B\n### three"))
        let one = bank.sections[0].questions[0]
        XCTAssertEqual(bank.alternative(to: one, avoiding: ["one"], history: [:])?.text, "two")
        XCTAssertNil(bank.alternative(to: one, avoiding: ["one", "two"], history: [:]))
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
        XCTAssertEqual(try store.questionBank(builtIn: builtIn).bank.sections.map(\.name), ["Mine"])
        try "oops".write(to: file, atomically: true, encoding: .utf8)
        let result = try store.questionBank(builtIn: builtIn)
        XCTAssertTrue(result.usedFallback)
        XCTAssertEqual(result.bank.sections.count, 3)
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
        XCTAssertNil(QuestionBank(sections: [QuestionSection(name: "A", questions: [Question(text: " ")])]))
    }

    func testSavingQuestionsKeepsABackup() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "my notes".write(to: folder.appendingPathComponent("questions.md"), atomically: true, encoding: .utf8)
        let bank = try XCTUnwrap(QuestionBank(sections: [QuestionSection(name: "A", questions: [Question(text: "One?")])]))
        try store.save(bank)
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
