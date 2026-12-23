// The maintainer's half of updates. tools/release.sh runs this; the private key arrives on standard
// input so it never appears in a command line or a file.
//
//   swift tools/sign-update.swift new                              prints a new private key
//   swift tools/sign-update.swift public                           prints the public key
//   swift tools/sign-update.swift release VERSION NOTES URL ZIP    prints update.json
import CryptoKit
import Foundation

let args = Array(CommandLine.arguments.dropFirst())
if args.first == "new" {
    print(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString())
    exit(0)
}
guard let line = readLine(), let data = Data(base64Encoded: line),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data) else {
    FileHandle.standardError.write(Data("error: no signing key was given\n".utf8))
    exit(1)
}
if args.first == "public" {
    print(key.publicKey.rawRepresentation.base64EncodedString())
} else if args.first == "release", args.count == 5 {
    let signature = try key.signature(for: Data(contentsOf: URL(fileURLWithPath: args[4]))).base64EncodedString()
    let release = ["version": args[1], "notes": args[2], "url": args[3], "signature": signature]
    let json = try JSONSerialization.data(withJSONObject: release, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    print(String(decoding: json, as: UTF8.self))
} else {
    exit(2)
}
