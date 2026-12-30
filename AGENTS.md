# Working on Sonder

Guidance for coding agents and people changing this repository. The [README](README.md) covers what the app does.

Sonder is a native macOS app for people who find a blank page hard. Many of them aren't technical. Prefer the simplest thing that works, and plain words on screen.

## Commands

| Task | Command |
| --- | --- |
| Run the tests | `swift test` |
| Build the app for Intel and Apple silicon | `./build.sh` |
| Scan for private details before committing | `tools/check-private.sh` |
| Rebuild the icon after changing `Resources/logo.png` | `swift tools/icon.swift` |

`tools/release.sh` and `tools/sign-update.swift` publish releases. Only the maintainer can run them, because they need the signing key.

Run the app on a throwaway journal, never a real one:

```bash
open dist/Sonder.app --args -journalFolder /tmp/sonder-test -requireUnlock NO -walkthroughSeen NO
```

- `-requireUnlock NO` skips Touch ID
- `-walkthroughSeen NO` shows the first-launch tour
- Add `--arch x86_64` after `open` to run the Intel version on Apple silicon

## Layout

`Sources/JournalCore` has the rules and no interface. Everything in it can be tested.

| File | Owns |
| --- | --- |
| `QuestionBank.swift` | Reading, writing and rotating questions, and tonight's mix of categories |
| `Entry.swift` | An answer, a question with its follow-ups, and their Markdown |
| `EntryStore.swift` | Files on disk: finding, reading and saving entries |
| `Transcript.swift` | Joining dictated text together |
| `AppUpdate.swift` | Checking and installing an update |

`Sources/Sonder` is the app.

| File | Owns |
| --- | --- |
| `Interview.swift` | The state of the evening. Views call it and hold no rules of their own |
| `InterviewView.swift` | Question, finished and past-entry screens |
| `AppLock.swift` | Touch ID and password |
| `Dictation.swift` | The microphone and speech recognition |
| `Updater.swift` | Asking about, downloading and reopening after an update |
| `Walkthrough.swift`, `QuestionEditor.swift`, `SettingsView.swift`, `Feedback.swift`, `Voice.swift` | What their names say |

## Rules that protect people's writing

Don't weaken these. Each one has tests or a reason beside it in the code.

1. **Never overwrite what the app hasn't read.** `EntryWriter` replaces a file only if its contents match what it last saw. Otherwise it starts a new file.
2. **An offloaded or unreadable file counts as existing.** Before macOS 14, iCloud leaves a hidden `.name.icloud` stand-in.
3. **Restore only what can be put back exactly.** An entry edited by hand is kept whole.
4. **The entry is the writer's own words.** Don't rewrite, summarize or score it.
5. **The entries are the only history.** Rotation reads past headings. Don't add a database that can disagree with them.
6. **Updating never changes `questions.md`.** An existing list is only read until the person clicks Save. Work out anything new in memory.
7. **Don't reword a question in `Resources/questions.md`.** People's own copies are matched to it by wording. A reworded default turns up in their list as one they need to sort.

## Rules that protect their privacy

1. **No journal text leaves the Mac** except through Apple's dictation and the person's own iCloud. Never put it in feedback, logs, errors or preferences.
2. **No analytics, and no network request the person didn't ask for.**
3. **The microphone is on only between Dictate and Stop.** Moving to another screen turns it off.
4. **Updates stay strict.** An update must be signed, newer, the same app and right for this macOS version. Don't add a way around any of these checks.
5. **The lock is not encryption.** Don't describe it as protecting files.
6. **Keep the hardened runtime.** `Resources/Sonder.entitlements` allows the microphone and nothing else.

## Never commit

Journal entries, `local.env`, signing keys, access tokens, email addresses or home-folder paths. Use invented text in tests and screenshots. `tools/check-private.sh` catches common cases, not all of them.

`local.env` can set `FEEDBACK_EMAIL` for a private build. Build anything you publish with `PUBLIC=1 ./build.sh`.

## Conventions

- macOS 13 is the oldest supported version, on Intel too. Check availability before using newer APIs.
- No outside packages. Use Apple's frameworks, and make the case in an issue if that isn't enough.
- Behavior changes in `JournalCore` need a test.
- Keep every control usable by keyboard and VoiceOver. Give icon-only buttons a label.
- Comments explain why, not what.

## Before you say it's done

- `swift test` and `tools/check-private.sh` pass
- `./build.sh` finishes without warnings
- You've used the change in the running app, in light and dark mode if it's visible
