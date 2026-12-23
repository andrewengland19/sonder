# Evening Journal

A small Mac app that interviews you each evening and saves your answers as a journal entry.

It asks three questions a night, with a short follow-up or two. Answer by clicking, typing or talking. Questions rotate, so one doesn't come back until the rest of its group has been used.

- **Your files, on your Mac.** Each day is a plain Markdown file in `iCloud Drive/Journal` (or `Documents/Journal` if iCloud Drive is off). There is no account and no tracking.
- **Your questions.** Change them in **Evening Journal > Edit Question List**.
- **Nothing to lose.** Entries save as you write. If a file was changed somewhere else, the app starts a new one instead of overwriting it.

Works on Intel and Apple silicon Macs with macOS 13 or later.

## What leaves your Mac

- **Dictation** uses Apple's speech recognition. It runs on the Mac where Apple supports that. Otherwise, Apple processes the audio online.
- **iCloud Drive** syncs your entries if you use it.
- **Check for Updates** contacts GitHub, only when you choose it.
- **Send Feedback** sends the message you write, plus your app and macOS versions. It never includes journal entries.

## Build it

You need Xcode 26 or later.

```bash
./build.sh
```

The app appears in `dist/`. To try it without touching your real journal:

```bash
open "dist/Evening Journal.app" --args -journalFolder /tmp/test-journal
```

Run the tests with `swift test`. Redraw the icon with `swift tools/icon.swift`.

Copies you build yourself aren't notarized by Apple. If a Mac blocks one, open **System Settings > Privacy & Security** and choose **Open Anyway**.

### Settings for private builds

`build.sh` reads an optional `local.env`, which git ignores:

```bash
FEEDBACK_EMAIL="you@example.com"
```

With an address, **Send Feedback** opens an email. Without one, it opens this project's Issues page. Use `PUBLIC=1 ./build.sh` for anything you publish, so the address is left out.

## How it's organized

| Path | What it does |
| --- | --- |
| `Sources/JournalCore` | Question list, rotation, reading and saving entries, dictation text, installing updates |
| `Sources/EveningJournal` | The app itself |
| `Resources/questions.md` | The questions a new journal starts with |

## License

[MIT](LICENSE)
