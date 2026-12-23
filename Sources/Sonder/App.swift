import SwiftUI

@main
struct SonderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var interview = Interview()
    @StateObject private var updater = Updater()
    @StateObject private var lock = AppLock()

    var body: some Scene {
        Window("Sonder", id: "main") {
            Group {
                if lock.isUnlocked { InterviewView(interview: interview) } else { LockView(lock: lock) }
            }
            .frame(minWidth: 620, minHeight: 560)
            .onAppear { delegate.interview = interview }
        }
        .defaultSize(width: 760, height: 660)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(updater.isBusy ? "Checking for Updates…" : "Check for Updates…") { updater.check() }
                    .disabled(updater.isBusy)
                Divider()
                Group {
                    Button("Walkthrough") { interview.startWalkthrough() }
                    Button("Edit Question List…") { interview.open(.questions) }
                    Button("Send Feedback…") { interview.open(.feedback) }
                }
                .disabled(!lock.isUnlocked)
            }
            CommandGroup(replacing: .newItem) {
                Button("Open Journal Folder") { interview.showFolder() }
                    .keyboardShortcut("o")
                    .disabled(!lock.isUnlocked)
                Divider()
                Button("Earlier Entry") { interview.showEarlier() }
                    .keyboardShortcut("[")
                    .disabled(!interview.canGoEarlier || !lock.isUnlocked)
                Button("Later Entry") { interview.showLater() }
                    .keyboardShortcut("]")
                    .disabled(interview.viewing == nil || !lock.isUnlocked)
                Button("Tonight") { interview.show(nil) }
                    .keyboardShortcut("t")
                    .disabled(interview.viewing == nil || !lock.isUnlocked)
            }
        }
        Settings { SettingsView(interview: interview, lock: lock) }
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
