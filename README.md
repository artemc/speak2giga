# <img src="docs/icon.png" width="40" align="top" alt=""> Speak2Giga

**Hold a key, speak Russian, and the text appears where your cursor is. On your Mac, in any app.**

A fork of [Speak2](https://github.com/zachswift615/speak2) by Zach Swift that adds GigaAM v4,
Sber's speech recognition model for Russian. It writes punctuation, capital letters and numbers itself.

Speech is recognized on your Mac, so your voice is not sent anywhere.

<p><picture>
  <source media="(max-width: 600px)" srcset="docs/speak2giga-narrow.webp">
  <img src="docs/speak2giga.webp" alt="Hold the fn key and speak: GigaAM, Whisper or Parakeet recognizes your words. Release the key: the finished Russian text, with punctuation and a date in digits, is in the message">
</picture></p>

## Quick start

You need a Mac with Apple Silicon (M1 or later), macOS 14 or later, and [Homebrew](https://brew.sh).

```sh
brew tap artemc/speak2giga https://github.com/artemc/speak2giga
brew install --cask artemc/speak2giga/speak2giga
```

Open Speak2Giga. The setup window asks for three things:

1. **Accessibility**, to notice the key and paste the text.
   On macOS 27.3 and later it [has another name](docs/guide.md#1-grant-accessibility-permission).
2. **Microphone**.
3. **A speech model**: choose **GigaAM v4** for Russian (about 480 MB).

Now click into any text field, hold `fn`, wait until the sun in the menu bar turns red,
and speak. Release `fn` to get the text.

## What you can do

- **Copy the last dictation again** with `Ctrl+Option+C`, if it went into the wrong window.
- **See the words while you speak**, as in the picture: turn on live transcription in **Settings > General**.
- **Dictate without holding the key**: press it twice to start and twice to stop.
- **Choose another key**, such as Right Option, Right Command or your own combination.
- **Teach it names and terms** in the personal dictionary. Russian case endings are left alone.
- **Find old dictations**: the last 500 are kept in the history on your Mac.
- **Remove filler words** with a language model, on your Mac or on a server you choose.
- **Dictate in other languages** with [Whisper or Parakeet](docs/guide.md#speech-recognition-models).

## What stays on your Mac

- Audio is always recognized on your Mac.
- Text leaves it only if you connect AI refinement to an external server.
- After pasting, your previous clipboard is put back.

## What it does not do

- It does not run on Intel Macs.
- GigaAM v4 understands only Russian here. For other languages, switch the model.
- It is not notarized by Apple. Homebrew removes the quarantine flag for you; if you install
  the DMG from [Releases](https://github.com/artemc/speak2giga/releases) by hand, run
  `xattr -dr com.apple.quarantine /Applications/Speak2Giga.app`

## More

- [Guide](docs/guide.md): setup step by step, models, settings, dictionary, troubleshooting
- [Moving from Speak2](docs/guide.md#moving-from-speak2): history, dictionary and settings are copied
- [Development](docs/development.md): build from source, tests, releases
- Update: `brew upgrade --cask artemc/speak2giga/speak2giga`

Found a problem? [Open an issue](https://github.com/artemc/speak2giga/issues).

## License

MIT. The original Speak2 is by Zach Swift, who states the MIT license in its README.
Licenses of GigaAM and its Core ML port are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Speech models: [GigaAM](https://github.com/salute-developers/GigaAM) by Sber,
[Whisper](https://github.com/openai/whisper) by OpenAI, run with [WhisperKit](https://github.com/argmaxinc/WhisperKit),
and Parakeet by NVIDIA, run with [FluidAudio](https://github.com/FluidInference/FluidAudio).
The names belong to their owners, who do not endorse this project. The model icons in the picture are our own drawings.

The background in the picture is a
[photo by Griffin Keller](https://unsplash.com/photos/7oS_26cb1Wo)
on [Unsplash](https://unsplash.com/license).
