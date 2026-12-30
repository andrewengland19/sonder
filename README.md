<p align="center"><img src="Resources/logo.png" width="140" alt="Sonder logo: an open book"></p>

# Sonder

A small Mac app that interviews you each evening and saves your answers as a journal entry.

It asks three questions a night, with a short follow-up or two. Answer by clicking, typing or talking. Two questions are about today. The third is something else: a reflection, a memory, a story or a big question. You can change that balance. Questions rotate, so you won't see the same few every week.

*Sonder* is the realization that everyone you pass is living a life as full as your own.

**[Install it](#install)** · **[Suggest something](#suggestions-and-problems)** · **[Work on the code](#work-on-the-code)**

## Install

You need a Mac with macOS 13 (Ventura) or later. Intel and Apple silicon both work.

1. Download the `.dmg` file from the [latest release](https://github.com/andrewengland19/sonder/releases/latest).
2. Open it and drag **Sonder** to **Applications**.
3. Open Sonder. Your Mac will say it can't verify the app, because Sonder isn't registered with Apple. Click **Done** or **Cancel**, not **Move to Trash**.
4. Go to **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**.

You only do steps 3 and 4 once. A short tour starts the first time the app opens. The download also includes a one-page [Start Here](docs/Start%20Here.pdf) guide.

## Using it

Everything is in the **Sonder** menu at the top left of your screen:

| To do this | Choose |
| --- | --- |
| See the tour again | Walkthrough |
| Change what you're asked, or how many questions aren't about today | Edit Question List |
| Pick a better reading voice, move your journal or turn off the lock | Settings |
| Get the newest version | Check for Updates |
| Send an idea or report a problem | Send Feedback |

Every question has a category: Everyday, Quick pick, Reflective, Memories, Stories or Big questions. If you added questions before version 1.1, they're at the top of the question list under **Needs a category**. They're still asked, in place of an everyday question, until you choose one.

Your entries are ordinary text files, one per day, in `iCloud Drive/Journal`. If iCloud Drive is off, they're in `Documents/Journal`. They're yours to read, copy or move, with or without Sonder.

## Your privacy

There is no account, no advertising and no tracking. This is everything that can leave your Mac:

- **Dictation** uses Apple's speech recognition. It runs on your Mac where Apple supports that. Otherwise, Apple processes the audio online.
- **iCloud Drive** syncs your entries, if you use it.
- **Check for Updates** contacts GitHub, only when you choose it.
- **Send Feedback** sends the message you write, plus your app and macOS versions. It never includes your journal.

Sonder asks for Touch ID or your Mac password when it opens. **This locks the app, not the files.** Anyone using your Mac account can still open your entries in Finder. To protect them if your Mac is lost, turn on FileVault in **System Settings > Privacy & Security**.

## Suggestions and problems

Ideas are welcome, and you don't need to write code. Use **Sonder > Send Feedback**, or [open an issue](https://github.com/andrewengland19/sonder/issues/new). Please don't paste private journal entries, because issues are public.

Found a security problem? Please [report it privately](SECURITY.md) instead.

## Work on the code

Sonder is written in Swift and SwiftUI, with no outside packages. It's built and tested with Xcode 26.

```bash
git clone https://github.com/andrewengland19/sonder.git
```

```bash
cd sonder && ./build.sh
```

The app appears in `dist/`. Try it on a throwaway journal, so your real one isn't touched:

```bash
open dist/Sonder.app --args -journalFolder /tmp/sonder-test
```

### Send a pull request

1. For anything bigger than a small fix, open an issue first so we can agree on the idea.
2. Fork the repository and make a branch.
3. Read [AGENTS.md](AGENTS.md). It covers how the code is organized and the rules that protect people's journals. It's written for coding agents and people alike.
4. Make your change. Add a test if you touch `Sources/JournalCore`.
5. Run both checks. They need to pass:

   ```bash
   swift test
   ```

   ```bash
   tools/check-private.sh
   ```

6. Open the pull request. Say what changed and how you tried it, with a screenshot if it's visible.

New questions for the starting list are a good first contribution. They're in [`Resources/questions.md`](Resources/questions.md).

## License

[MIT](LICENSE)
