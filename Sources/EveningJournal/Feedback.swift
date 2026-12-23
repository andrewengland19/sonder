import SwiftUI

/// Where feedback goes. A copy built with an address remembers it, because published updates
/// are built without one.
enum Feedback {
    static let page = Bundle.main.object(forInfoDictionaryKey: "ProjectPage") as? String ?? ""

    static var address: String? {
        let defaults = UserDefaults.standard
        if let built = Bundle.main.object(forInfoDictionaryKey: "FeedbackEmail") as? String, !built.isEmpty {
            if defaults.string(forKey: "feedbackEmail") != built { defaults.set(built, forKey: "feedbackEmail") }
            return built
        }
        return defaults.string(forKey: "feedbackEmail")
    }

    static let details: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let mac = ProcessInfo.processInfo.operatingSystemVersion
        return "Evening Journal \(version), macOS \(mac.majorVersion).\(mac.minorVersion).\(mac.patchVersion)"
    }()

    static func link(kind: String, message: String) -> URL? {
        let subject = "Evening Journal: \(kind)"
        let body = "\(message)\n\n\(details)"
        var parts: URLComponents?
        if let address {
            parts = URLComponents()
            parts?.scheme = "mailto"
            parts?.path = address
            parts?.queryItems = [.init(name: "subject", value: subject),
                                 .init(name: "body", value: body.replacingOccurrences(of: "\n", with: "\r\n"))]
        } else {
            parts = URLComponents(string: page + "/issues/new")
            parts?.queryItems = [.init(name: "title", value: subject), .init(name: "body", value: body)]
        }
        // A bare plus sign means a space in web addresses.
        let query = parts?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts?.percentEncodedQuery = query
        return parts?.url
    }
}

struct FeedbackView: View {
    @ObservedObject var interview: Interview
    @State private var kind = "Idea"
    @State private var message = ""
    @State private var status: String?
    @FocusState private var writing: Bool

    private var ready: Bool { !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Send feedback").font(.system(size: 22, design: .serif))
            Picker("Kind", selection: $kind) {
                ForEach(["Idea", "Problem", "Question"], id: \.self) { Text($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            TextEditor(text: $message)
                .font(.system(size: 15))
                .scrollContentBackground(.hidden)
                .focused($writing)
                .padding(8)
                .frame(height: 170)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.35)))
                .accessibilityLabel("Your message")
            Text(status ?? hint).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Copy message") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(kind): \(message)\n\n\(Feedback.details)", forType: .string)
                    status = Feedback.address.map { "Copied. Paste it into an email to \($0)." } ?? "Copied."
                }
                .disabled(!ready)
                Spacer()
                Button("Close") { interview.sheet = nil }.keyboardShortcut(.cancelAction)
                Button(Feedback.address == nil ? "Continue on the web" : "Email it") {
                    if let link = Feedback.link(kind: kind, message: message), NSWorkspace.shared.open(link) {
                        status = Feedback.address == nil ? "Finish sending it in your browser."
                            : "Your mail app has the message. Click Send there to finish."
                    } else {
                        status = "That couldn't be opened. Use Copy message instead."
                    }
                }
                .disabled(!ready)
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
        }
        .padding(22)
        .frame(width: 500)
        .tint(.ink)
        .onAppear { writing = true }
    }

    private var hint: String {
        "Your journal is never included. Only this message and your app and macOS versions are."
    }
}
