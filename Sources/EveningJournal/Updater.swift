import AppKit
import JournalCore

/// Checks the release page when asked to, and replaces this app with a newer signed copy.
@MainActor
final class Updater: ObservableObject {
    @Published private(set) var isBusy = false

    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    private let publicKey = Bundle.main.object(forInfoDictionaryKey: "UpdatePublicKey") as? String ?? ""
    private let feed = (Bundle.main.object(forInfoDictionaryKey: "UpdateFeed") as? String).flatMap(URL.init(string:))

    func check() {
        guard !isBusy else { return }
        guard let feed, !publicKey.isEmpty else {
            return tell("Updates aren't set up yet", "This is a test copy, version \(version).")
        }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                let release = try JSONDecoder().decode(AppRelease.self, from: await Self.fetch(feed))
                guard AppUpdate.isNewer(release.version, than: version) else {
                    return tell("You're up to date", "Evening Journal \(version) is the latest version.")
                }
                guard ask(release) else { return }
                try await install(release, from: feed)
            } catch let problem as UpdateProblem {
                tell("The update wasn't installed", problem.localizedDescription)
            } catch {
                tell("Couldn't get the update", "Check your internet connection and try again. Your journal and this version of the app are unchanged.")
            }
        }
    }

    private func install(_ release: AppRelease, from feed: URL) async throws {
        // Local files are only for trying out an update before publishing it.
        guard release.url.scheme == "https" || feed.isFileURL else { throw UpdateProblem.notSigned }
        let archive = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: archive) }
        try await Self.fetch(release.url).write(to: archive)
        let (app, key) = (Bundle.main.bundleURL, publicKey)
        try await Task.detached {
            try AppUpdate.install(archive: archive, signature: release.signature, publicKey: key, over: app)
        }.value
        reopen(app)
    }

    private nonisolated static func fetch(_ url: URL) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw URLError(.badServerResponse) }
        return data
    }

    /// Opens the new copy once this one has saved and quit.
    private func reopen(_ app: URL) {
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.1; done; app=$1; shift; exec /usr/bin/open \"$app\" --args \"$@\"",
                            String(ProcessInfo.processInfo.processIdentifier), app.path] + CommandLine.arguments.dropFirst()
        try? helper.run()
        NSApp.terminate(nil)
    }

    private func ask(_ release: AppRelease) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Version \(release.version) is available"
        alert.informativeText = "\(release.notes)\n\nYou have version \(version). The app will close, update and reopen. Your entries and questions won't change."
        alert.addButton(withTitle: "Update Now")
        alert.addButton(withTitle: "Not Now")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func tell(_ title: String, _ text: String) {
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = (title, text)
        alert.runModal()
    }
}
