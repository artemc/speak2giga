# Changelog

## 2.1.0 - 2026-12-28

- **New icon**: a sun setting over water, in the Dock and in the menu bar. The menu bar icon is still orange while the microphone starts and red while it records.
- README is shorter. Details moved to the [guide](https://github.com/artemc/speak2giga/blob/main/docs/guide.md) and [development](https://github.com/artemc/speak2giga/blob/main/docs/development.md) pages.

## 2.0.1 - 2026-12-25

- **Fixed:** the Grant button next to Accessibility did nothing when macOS already had a record for the app. It now opens System Settings.
- README explains the permission screen on macOS 27.3 and later, where it is called **System & App Protection Override**.

## 2.0.0 - 2026-12-23

First release of Speak2Giga, a fork of [Speak2](https://github.com/zachswift615/speak2) 1.11.0 made for dictating in Russian.

- **GigaAM v4**: Sber's speech recognition model for Russian, with punctuation, casing and numbers. Runs on your Mac, about 480 MB to download.
- **Copy last transcription**: Ctrl+Option+C puts your latest dictation on the clipboard, for when it was pasted into the wrong place. The hotkey can be changed or turned off.
- **Russian in the personal dictionary**: corrects close misspellings and leaves case endings alone.
- **Its own app**: installs next to Speak2. On first launch it copies your history, dictionary and settings; downloaded Whisper models, the selected model and API keys are not copied. macOS asks for Accessibility and Microphone access again.
- **Homebrew** install and updates.
