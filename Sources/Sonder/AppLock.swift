import LocalAuthentication
import SwiftUI

/// Asks for Touch ID, or the Mac password where Touch ID isn't available, when the app opens.
///
/// This keeps people from opening the app. It doesn't encrypt anything: entries stay ordinary
/// files that the Mac account can read.
@MainActor
final class AppLock: ObservableObject {
    @Published private(set) var isUnlocked: Bool
    @Published private(set) var isRequired: Bool
    @Published private(set) var isAsking = false

    private static let key = "requireUnlock"

    init() {
        UserDefaults.standard.register(defaults: [Self.key: true])
        let required = UserDefaults.standard.bool(forKey: Self.key)
        isRequired = required
        isUnlocked = !required
    }

    func unlock() {
        guard !isUnlocked, !isAsking else { return }
        Task { if await confirm("open your journal") { isUnlocked = true } }
    }

    /// Turning the lock off needs the same proof as getting past it.
    func setRequired(_ required: Bool) {
        guard required != isRequired, !isAsking else { return }
        Task {
            if !required, !(await confirm("turn off its lock")) { return }
            UserDefaults.standard.set(required, forKey: Self.key)
            isRequired = required
        }
    }

    private func confirm(_ reason: String) async -> Bool {
        isAsking = true
        defer { isAsking = false }
        do {
            // Covers Touch ID, Apple Watch and the account password; macOS chooses.
            return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch let error as LAError where error.code == .passcodeNotSet {
            // An account with no password has nothing to check, and must not be shut out.
            return true
        } catch {
            return false
        }
    }
}

struct LockView: View {
    @ObservedObject var lock: AppLock

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text("Sonder is locked").font(.system(size: 26, design: .serif))
            Button(lock.isAsking ? "Waiting…" : "Unlock") { lock.unlock() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(lock.isAsking)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
        .tint(.ink)
        .onAppear { lock.unlock() }
    }
}
