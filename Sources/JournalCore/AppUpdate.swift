import CryptoKit
import Foundation

/// The small file published beside each release.
public struct AppRelease: Codable, Equatable, Sendable {
    public var version: String
    public var notes: String
    public var url: URL
    /// Ed25519 signature of the zip at `url`, in base64.
    public var signature: String

    public init(version: String, notes: String, url: URL, signature: String) {
        (self.version, self.notes, self.url, self.signature) = (version, notes, url, signature)
    }
}

public enum UpdateProblem: LocalizedError, Equatable {
    case notSigned, wrongApp, notNewer, needsNewerMac(String), cantReplace

    public var errorDescription: String? {
        switch self {
        case .notSigned: return "The download couldn't be verified, so it wasn't installed."
        case .wrongApp: return "The download isn't a copy of this app, so it wasn't installed."
        case .notNewer: return "The download isn't newer than this version, so it wasn't installed."
        case .needsNewerMac(let version): return "This update needs macOS \(version) or later."
        case .cantReplace: return "Move Evening Journal to your Applications folder, open it from there, and try again."
        }
    }
}

public enum AppUpdate {
    public static func isNewer(_ version: String, than current: String) -> Bool {
        version.compare(current, options: .numeric) == .orderedDescending
    }

    /// Replaces the app at `app` with the one in `archive`. Nothing is touched until the download
    /// has passed every check, and the swap itself either completes or leaves the old app in place.
    public static func install(
        archive: URL, signature: String, publicKey: String, over app: URL,
        macOS: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) throws {
        guard let keyData = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
              let signatureData = Data(base64Encoded: signature),
              key.isValidSignature(signatureData, for: try Data(contentsOf: archive))
        else { throw UpdateProblem.notSigned }

        let fm = FileManager.default
        // macOS runs a freshly downloaded app from a hidden read-only copy until it is moved.
        guard !app.path.contains("/AppTranslocation/"), fm.isWritableFile(atPath: app.deletingLastPathComponent().path),
              let work = try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        else { throw UpdateProblem.cantReplace }
        defer { try? fm.removeItem(at: work) }

        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", archive.path, work.path]
        try unzip.run()
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0,
              let new = try fm.contentsOfDirectory(at: work, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "app" }),
              let newInfo = info(new), let oldInfo = info(app),
              newInfo["CFBundleIdentifier"] as? String == oldInfo["CFBundleIdentifier"] as? String,
              let newVersion = newInfo["CFBundleShortVersionString"] as? String,
              let oldVersion = oldInfo["CFBundleShortVersionString"] as? String
        else { throw UpdateProblem.wrongApp }
        guard isNewer(newVersion, than: oldVersion) else { throw UpdateProblem.notNewer }

        let needed = newInfo["LSMinimumSystemVersion"] as? String ?? "0"
        guard !isNewer(needed, than: "\(macOS.majorVersion).\(macOS.minorVersion).\(macOS.patchVersion)") else {
            throw UpdateProblem.needsNewerMac(needed)
        }
        _ = try fm.replaceItemAt(app, withItemAt: new)
    }

    private static func info(_ app: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    }
}
