import AVFoundation
import SwiftUI

struct SettingsView: View {
    @ObservedObject var interview: Interview
    @AppStorage("voice") private var chosen = ""
    @State private var voices = Voice.installed

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Reading voice").font(.headline)
                HStack {
                    Picker("Voice", selection: $chosen) {
                        Text("Best available").tag("")
                        ForEach(voices, id: \.identifier) { Text(Voice.label($0)).tag($0.identifier) }
                    }
                    .labelsHidden()
                    Button("Preview") { interview.speak("What was the best thing that happened today?") }
                }
                Text(voices.contains { $0.quality != .default }
                     ? "More voices are free to download from Apple."
                     : "Only basic voices are installed. Apple has free ones that sound much more natural.")
                    .foregroundStyle(.secondary)
                Button("Get better voices…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent")!)
                }
                Text("In the window that opens, click the ⓘ beside System Voice, find your language, and download a voice marked Premium or Enhanced. It then appears here.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Journal folder").font(.headline)
                Text(interview.folder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
                    .replacingOccurrences(of: "~/Library/Mobile Documents/com~apple~CloudDocs", with: "iCloud Drive"))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                HStack {
                    Button("Change…") { chooseFolder() }
                    Button("Show in Finder") { interview.showFolder() }
                }
                Text("Entries already written stay in the old folder. Move them yourself if you want them together.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear { voices = Voice.installed }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            voices = Voice.installed
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles, panel.canCreateDirectories) = (true, false, true)
        panel.directoryURL = interview.folder
        panel.prompt = "Use This Folder"
        if panel.runModal() == .OK, let url = panel.url { interview.use(folder: url) }
    }
}
