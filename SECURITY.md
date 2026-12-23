# Security

## Report a problem

Please report security problems privately, through **[Report a vulnerability](https://github.com/andrewengland19/sonder/security/advisories/new)** on GitHub. Don't open a public issue, and don't include real journal entries.

Fixes go into the newest release. Older versions aren't updated separately.

## What Sonder protects

- **Updates** install only if they carry the developer's Ed25519 signature, are newer, are the same app and support your macOS version. A failed update leaves the current app in place.
- **The app itself** uses Apple's hardened runtime, so other programs can't load code into it to borrow its microphone access.
- **New journal folders** are closed to other accounts on the Mac.
- **Opening the app** asks for Touch ID or the Mac password, unless you turn that off.

## What it doesn't

- **Entries aren't encrypted by Sonder.** They're plain text files, so anyone using your Mac account can read them, and so can other apps you've allowed to see those files. Use FileVault to protect a lost Mac.
- **Sonder isn't notarized by Apple.** Download it only from this repository's releases.
