import SwiftUI

@main
struct EveningJournalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var interview = Interview()
    @StateObject private var updater = Updater()

    var body: some Scene {
        Window("Evening Journal", id: "main") {
            InterviewView(interview: interview)
                .frame(minWidth: 620, minHeight: 560)
                .onAppear { delegate.interview = interview }
        }
        .defaultSize(width: 760, height: 660)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(updater.isBusy ? "Checking for Updates…" : "Check for Updates…") { updater.check() }
                    .disabled(updater.isBusy)
                Divider()
                Button("Walkthrough") { interview.startWalkthrough() }
                Button("Edit Question List…") { interview.open(.questions) }
                Button("Send Feedback…") { interview.open(.feedback) }
            }
            CommandGroup(replacing: .newItem) {
                Button("Open Journal Folder") { interview.showFolder() }
                    .keyboardShortcut("o")
                Divider()
                Button("Earlier Entry") { interview.showEarlier() }
                    .keyboardShortcut("[")
                    .disabled(!interview.canGoEarlier)
                Button("Later Entry") { interview.showLater() }
                    .keyboardShortcut("]")
                    .disabled(interview.viewing == nil)
                Button("Tonight") { interview.show(nil) }
                    .keyboardShortcut("t")
                    .disabled(interview.viewing == nil)
            }
        }
        Settings { SettingsView(interview: interview) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var interview: Interview?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        interview?.dictation.stop()
        interview?.save()
    }
    func applicationDidBecomeActive(_ notification: Notification) { interview?.appBecameActive() }
}
