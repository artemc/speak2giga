# Speak2Giga

Local voice dictation for macOS. Hold the fn key (configurable) to speak, release to transcribe. Works with any application.

Speech is recognized on your Mac using [GigaAM](https://github.com/salute-developers/GigaAM), [WhisperKit](https://github.com/argmaxinc/WhisperKit) or [Parakeet](https://github.com/FluidInference/FluidAudio). Audio never leaves it.

Speak2Giga is a fork of [Speak2](https://github.com/zachswift615/speak2) by Zach Swift, made for dictating in Russian. It adds:

- **GigaAM v4** - Sber's speech recognition model for Russian, with punctuation, casing and numbers
- **Copy last transcription** - Ctrl+Option+C puts your latest dictation on the clipboard, for when it was pasted into the wrong place
- **Russian in the personal dictionary** - corrects misspellings without breaking case endings

It installs next to the original Speak2 under its own name. For everything the two have in common, see the original [User Guide](https://moonquakemedia.com/guides/speak2/).

## Features

- **Push-to-talk or toggle dictation** - Hold a hotkey to record, or double-press to toggle on/off
- **Live transcription overlay** - See your words appear in real time as you speak
- **Any microphone** - Built-in mic, USB interfaces (multi-channel too), AirPods and other Bluetooth headsets; pick a device or follow the system default, and survive device switches mid-dictation
- **Multiple speech engines** - GigaAM v4, WhisperKit (5 model sizes), Parakeet v2 and v3
- **AI text refinement** - A built-in LLM, Ollama or any OpenAI-compatible server cleans up filler words and false starts
- **Personal dictionary** - Phonetic matching corrects names, jargon, and technical terms
- **Transcription history** - Browse, search, and export your last 500 transcriptions
- **Custom hotkeys** - Fn, Right Option, Right Command, Hyper Key, or any custom key combo
- **Clipboard restoration** - Automatically restores your clipboard after pasting
- **Private** - Speech recognition runs locally on Apple Silicon. Text leaves your Mac only if you connect AI refinement to an external server

## Speech Recognition Models

For Russian, choose **GigaAM v4**. The Whisper `.en` models only understand English.

| Model | Size | Languages | Best For |
|-------|------|-----------|----------|
| **Whisper tiny.en** | ~150 MB | English only | Fastest, lowest resource usage |
| **Whisper base.en** | ~150 MB | English only | Recommended balance of speed/accuracy |
| **Whisper small.en** | ~490 MB | English only | Better accuracy |
| **Whisper large-v3** | ~3.1 GB | 100+ languages | Best accuracy, multilingual |
| **Whisper large-v3 turbo** | ~1.1 GB | 100+ languages | Fast + accurate, multilingual |
| **Parakeet v2** | ~460 MB | English only | Most accurate Parakeet for English |
| **Parakeet v3** | ~480 MB | 25 languages | Alternative multilingual option |
| **GigaAM v4** | ~480 MB | Russian | Best for Russian; punctuation, casing and numbers included |

Sizes are what is downloaded.

You can download multiple models and switch between them from the menu bar. Only one model is loaded at a time to conserve memory.

The two large-v3 models detect the language themselves. If they get it wrong, set **Spoken language** in **Settings > Models**.

### Where Models Are Stored

| What | Folder |
|------|--------|
| GigaAM | `~/Library/Application Support/Speak2Giga/Models/gigaam-v4/` |
| Whisper | `~/Library/Application Support/Speak2Giga/Models/models/argmaxinc/whisperkit-coreml/` |
| Whisper tokenizers (a few MB) | `~/Documents/huggingface/` |
| Parakeet | `~/Library/Application Support/FluidAudio/Models/` |
| Built-in AI refinement model | `~/Library/Caches/huggingface/hub/` |

To keep GigaAM and Whisper elsewhere, such as an external drive, change the location in **Settings > Models**. You can move the models you already have or start fresh.

The other folders are fixed. Parakeet's is shared with Speak2 and other apps built on FluidAudio, so deleting a Parakeet model here removes it for them too.

## Requirements

- macOS 14.0 or later
- Apple Silicon Mac (M1 or later)

## Installation

```bash
brew tap artemc/speak2giga https://github.com/artemc/speak2giga
brew install --cask artemc/speak2giga/speak2giga
```

Update with `brew upgrade --cask artemc/speak2giga/speak2giga`.

The app isn't notarized by Apple. The cask removes the quarantine flag, so macOS doesn't run its Gatekeeper check on it. If you install the DMG from [Releases](https://github.com/artemc/speak2giga/releases) by hand, do it yourself:

```bash
xattr -dr com.apple.quarantine /Applications/Speak2Giga.app
```

### Moving from Speak2

On first launch Speak2Giga copies your history, dictionary and settings from Speak2. Speak2's own data isn't changed. Not copied: downloaded Whisper models, the selected model, and API keys. macOS asks for Accessibility and Microphone access again, because this is a separate app.

If both apps are running, give them different dictation hotkeys, or both will record at once.

### Build from source

```bash
git clone https://github.com/artemc/speak2giga.git
cd speak2giga

# Install Metal toolchain (required once for MLX GPU shaders)
xcodebuild -downloadComponent MetalToolchain

# Build
xcodebuild build -scheme Speak2 -configuration Release -destination 'platform=macOS' \
  -derivedDataPath .derivedData

# Package it as build/Speak2Giga.app
./scripts/create-app-bundle.sh
codesign --force --deep --sign - --entitlements Sources/Speak2.entitlements build/Speak2Giga.app
```

The Swift target and scheme are still called `Speak2`, to keep merges from the original simple.

> **Note:** You must use `xcodebuild` (not `swift build`) because the MLX dependency requires Xcode's build system to compile Metal shaders. `swift build` will compile but the app will crash at runtime when the built-in LLM feature is used.

### Run

```bash
open build/Speak2Giga.app
```

### Tests

Tests can still use the Swift CLI since they don't exercise Metal:

```bash
swift test
```

Microphone capture has an opt-in hardware regression suite that starts real capture and switches the
default input device mid-recording (the same thing AirPods do when they activate their microphone).
It needs microphone access for the test process and at least two input devices:

```bash
SPEAK2_AUDIO_HARDWARE_TESTS=1 swift test --filter AudioCaptureHardwareTests
```

## Releasing a New Version

Speak2Giga has its own version numbers. The first release, 2.0.0, is based on Speak2 1.11.0.

1. Update `AppState.appVersion` in `Sources/Models/AppState.swift`, and both `CFBundleShortVersionString` and `CFBundleVersion` in `Sources/Info.plist`. The release fails if they differ.
2. Add a `## <version> - <date>` section to `CHANGELOG.md`. It becomes the release notes, and the release fails without it.
3. Merge to `main`, then push the tag `v<version>`.

`release.yml` builds and signs the app, publishes the DMG and updates `Casks/speak2giga.rb`. It needs the repository secrets `SIGNING_P12_BASE64` and `SIGNING_P12_PASSWORD`, made with `scripts/make-signing-cert.sh`. Always use the same certificate, or macOS asks for the app's permissions again.

## First Launch Setup

On first launch, a setup window will appear. You need to:

### 1. Grant Accessibility Permission

This is required for global fn key detection.

#### Installed app
<img width="456" height="356" alt="Screenshot 2025-12-01 at 2 13 06 PM" src="https://github.com/user-attachments/assets/fdd923ad-672a-4405-8db2-68e4529cd4d1" />

Click "Grant" next to Accessibility on the first launch window

<img width="466" height="183" alt="image" src="https://github.com/user-attachments/assets/28d9d0f9-25fb-4d7a-9396-1fad03426128" />

Then click Open System Settings

<img width="468" height="55" alt="image" src="https://github.com/user-attachments/assets/4b80e39e-0dec-4a19-8a6e-517c9fd4d578" />

Then find Speak2Giga in the list and toggle the permission switch on and authenticate with password or fingerprint. If Speak2Giga is not in the list, click the `+` button and choose Speak2Giga in your Applications folder.

**macOS 27.3 and later** call this permission **System & App Protection Override** and show a red warning for every app that asks for it. In **System Settings > Privacy & Security > System & App Protection Override**, click `+`, pick Speak2Giga and choose **Override System Protections**. **Choose Apps** isn't enough: the global hotkey may not work and text is pasted only into the apps you picked. Press OK on each line, allow the override, then quit and reopen Speak2Giga.

#### Building from source

**Option A:** Add Speak2Giga directly
1. Open **System Settings > Privacy & Security > Accessibility**
2. Click the **+** button
3. Press **Cmd+Shift+G** and navigate to `build/Speak2Giga.app`
4. Select Speak2Giga and enable it

**Option B:** Enable Terminal (easier for development)
1. Open **System Settings > Privacy & Security > Accessibility**
2. Find **Terminal** in the list and toggle it **ON**
3. This allows any app run from Terminal to use accessibility features

### 2. Grant Microphone Permission
Click "Grant" next to Microphone. And click "Allow" on the permission window that pops up.

### 3. Download Speech Model

Choose a model and click "Download". For Russian, choose **GigaAM v4** (~480 MB). For English only, **Whisper base.en** (~150 MB) is a good balance of speed and accuracy.

See the [Speech Recognition Models](#speech-recognition-models) section above for all available options.

**Note:** Large models (large-v3, large-v3 turbo) will prompt for confirmation before downloading due to their size. Parakeet takes longer to load initially (~20-30 seconds) as it compiles the neural engine model. Subsequent loads are faster. The menu bar icon will show a spinning indicator while loading.

Once all three items show checkmarks, the setup window will indicate completion and you can close it.

> **Note:** Speak2Giga automatically detects when permissions are granted and will start the hotkey listener without a restart. In rare cases, macOS may not register the permission change immediately - if the hotkey doesn't respond after granting permissions, quit and relaunch Speak2Giga.

## Usage

1. **Hold the fn key** - The microphone starts (menu bar icon turns orange and a "Starting microphone…" panel appears), then recording begins (icon turns red)
2. **Speak** - Once the icon is red, say what you want to type (live transcription overlay shows your words in real time)
3. **Release fn key** - Final transcription happens (icon shows spinner), text is refined if enabled, then pasted

The transcribed text is automatically pasted into whatever application text field has focus.

### Recording Modes

Speak2Giga supports two recording modes, configurable in **Settings > General**:

| Mode | How It Works |
|------|-------------|
| **Hold** (default) | Hold the hotkey to record, release to transcribe |
| **Toggle** | Press the hotkey twice to start recording, press twice again to stop and transcribe |

Toggle mode uses a 400ms window to detect the double-press. This is useful if you don't want to hold a key down for long dictations.

### Live Transcription Overlay

When enabled (**Settings > General**), a floating overlay appears at the bottom of your screen while recording. It shows your words in real time as you speak:

- **Confirmed text** appears in normal weight as the engine locks in words
- **Unconfirmed text** appears in italic as the engine processes your speech
- A pulsing red dot indicates active recording
- The panel auto-sizes and stays centered on screen
- Works across all spaces and full-screen apps

Live transcription uses streaming recognition - the same audio is also transcribed as a complete pass when you stop recording for maximum accuracy. Whether or not the overlay is enabled, the full recording is buffered in memory and transcribed in one pass at the end, so there is no limit on recording length.

### Microphone & Bluetooth Headsets

All audio capture goes through a single `AudioCaptureService` that converts any input device (built-in mic, USB interfaces, AirPods and other Bluetooth headsets) to 16 kHz mono. If the input device or its format changes mid-recording — AirPods do this when they switch to their microphone profile — capture is rebuilt automatically and recording continues. Expect a short gap (about a second) right after the switch while macOS re-routes audio.

**Choosing a microphone:** Settings → General → Microphone (also in the menu bar dropdown). "System Default" follows macOS's current input; pick a specific device if macOS keeps choosing the wrong one (when a headset disconnects, macOS can fall back to a silent virtual device such as a conferencing or loopback driver). If the chosen device isn't connected, the system default is used.

The menu bar icon turns orange (and an on-screen "Starting microphone…" panel appears) while the microphone is starting, and red once audio is actually flowing — with Bluetooth headsets that can take a couple of seconds, so wait for red before speaking. To make back-to-back dictations start instantly, set **Keep microphone ready after dictation** in Settings → General → Microphone; the trade-off is that the system's mic-in-use indicator stays on for that window. If a recording contained only digital silence, Speak2Giga shows an error naming the input device instead of pasting nothing.

**Debugging audio problems:** `defaults write io.github.artemc.speak2giga debugSaveRecordings -bool YES` keeps the last five raw recordings in `~/Library/Application Support/Speak2Giga/debug-recordings/`.

### Menu Bar

Speak2Giga runs as a menu bar app (no dock icon). Look for the microphone icon:

- **White/Black (depending on macOS theme)** - Idle, ready to record
- **Yellow spinning arrows** - Loading model
- **Orange mic outline** - Starting the microphone (audio not flowing yet — wait for red)
- **Red mic** - Recording in progress
- **Cyan spinner** - Transcribing
- **Purple sparkles** - AI refinement in progress

The menu shows a status line at the top indicating the current state (e.g., "Ready - GigaAM v4").

#### Switching Models
Click the menu bar icon and select **Model** to switch between downloaded models. Models not yet downloaded show a ↓ indicator - clicking them opens the setup window to download.

#### Choosing a Microphone
Click the menu bar icon and select **Microphone** to pick an input device (or **System Default**, which names the device macOS is currently using). The same picker, plus **Keep microphone ready after dictation**, is in **Settings > General > Microphone**.

#### Choosing Hotkey

You can choose from several hotkey options in **Settings > General** or the menu bar **Hotkey** submenu:

| Hotkey | Description |
|--------|-------------|
| **Fn** (default) | Function key |
| **Right Option** | Right Option/Alt key |
| **Right Command** | Right Command key |
| **Hyper Key** | Ctrl+Option+Cmd+Shift (all four modifiers) |
| **Ctrl+Option+Space** | Three-key combo |
| **Custom** | Any key or key+modifier combo you define |

**Custom hotkeys** let you record any key combination using a capture interface. You can save multiple custom combos and switch between them. Supports single keys, modifier-only triggers, and key+modifier combinations.

Sometimes external keyboards don't send the function key reliably. In that case, choose one of the alternative options.

#### Settings

Click **Settings...** (⌘,) from the menu bar to open the unified settings window with five tabs:

- **General** - Hotkey configuration, copy-last hotkey, recording mode (hold/toggle), release delay, microphone selection and keep-ready window, live transcription toggle, history on/off and auto-delete, clipboard restore delay, permissions, launch at login
- **Models** - Download, manage, and delete speech recognition models; spoken language; storage location
- **Dictionary** - Manage your personal dictionary (add, edit, import/export words)
- **History** - Browse, search, and export your transcription history
- **AI Refine** - Configure optional AI post-processing to clean up transcriptions

#### Add Word
Click **Add Word...** from the menu bar for quick dictionary word addition without opening the full settings window.

#### Personal Dictionary

Speak2Giga includes a personal dictionary feature that helps improve transcription accuracy for names, technical terms, industry jargon, and unique spellings.

**Accessing the Dictionary:**
- Click the menu bar icon → **Add Word...** for quick word addition
- Open **Settings > Dictionary** for full dictionary management

**Adding Words:**

Each dictionary entry can include:
| Field | Required | Description |
|-------|----------|-------------|
| Word | Yes | The correct spelling you want |
| Aliases | No | Common misspellings or mishearings (comma-separated) |
| Pronunciation | No | Phonetic hint for words spelled differently than pronounced |
| Category | No | Organization (Names, Technical, Medical, etc.) |
| Language | Yes | Which language this word belongs to (26 languages supported) |

**How It Works:**

When you speak, the transcription is post-processed using your dictionary:
1. **Alias matching** - Direct replacement of known misspellings (exact match, case-insensitive)
2. **Phonetic matching** - Multiple algorithms catch similar-sounding words:
   - **Soundex** - Traditional phonetic encoding
   - **Metaphone** - Better handling of English pronunciation rules
   - **Fuzzy matching** - Catches words with 70%+ similarity (80%+ for Russian)

Only entries in the language selected in **Settings > Dictionary** are applied.

Soundex and Metaphone only work for Latin letters. For Russian, close misspellings are corrected and case endings are left alone ("Москве" stays as it is with "Москва" in the dictionary). To get an English term from Russian speech, put how it sounds in **Pronunciation**: word `Kubernetes`, pronunciation `кубернетес`.

**Using the Pronunciation Field:**

The pronunciation field helps when a word is spelled very differently from how it sounds. When set, phonetic matching uses the pronunciation hint instead of the word's spelling.

| Word | Pronunciation | Why |
|------|---------------|-----|
| Nguyen | "Win" | Vietnamese name pronounced differently than spelled |
| Siobhan | "Shivon" | Irish name with non-obvious pronunciation |
| GIF | "Jif" | If you prefer the soft G pronunciation |
| SQL | "Sequel" | Matches the spoken acronym |

**Examples:**

| Scenario | Word | Aliases | Pronunciation |
|----------|------|---------|---------------|
| Company name | Anthropic | Antropik, Anthropik | *(not needed - sounds like spelling)* |
| Technical term | Kubernetes | Cooper Netties, Kubernetties | *(not needed)* |
| Person's name | Siobhan | Shivon, Shavon | Shivon |
| Acronym | AWS | | Amazon Web Services |

For most words, you won't need the pronunciation field - phonetic matching will handle common mishearings automatically. Use it only when the spelling is very different from the sound.

**Right-Click Service:**

You can also add words directly from any application:
1. Select/highlight any text
2. Right-click → **Services** → **Add to Speak2Giga Dictionary**
3. Choose to add as a new word or as an alias to an existing word

> **Note:** The service may require logging out and back in to appear after first install.

**Import/Export:**

The dictionary can be exported to JSON and imported on another machine via **Settings > Dictionary**.

#### Transcription History

Speak2Giga keeps a history of your last 500 transcriptions, grouped by date (Today, Yesterday, Last 7 Days, etc.).

- Open **Settings > History** to browse, search, and export your transcription history
- Press **Ctrl+Option+C** in any app to copy your most recent transcription, then paste it wherever you need it. Change or turn off the hotkey in **Settings > General**. The same action is in the menu bar as **Copy Last Transcription**.
- Click the copy icon on any entry to copy it to your clipboard
- Use the model filter dropdown to show only transcriptions from a specific model
- Long transcriptions show a "Show More" toggle to expand the full text
- Each entry records the text, timestamp, model used, language, and audio length

History is stored locally at `~/Library/Application Support/Speak2Giga/transcription_history.json`.

#### AI Text Refinement

Speak2Giga can optionally clean up transcribed text using an LLM before pasting. This removes filler words, false starts, repetitions, and verbal noise - on your Mac by default, or on a server you choose.

Open **Settings > AI Refine** to choose a mode:

| Mode | Description |
|------|-------------|
| **Off** | No refinement - raw transcription is pasted directly |
| **Built-in (recommended)** | Downloads a small LLM (~880 MB) that runs locally via MLX |
| **External Server** | Sends text to Ollama or any OpenAI-compatible server |

**Built-in mode:**

1. Select **Built-in (recommended)** in Settings > AI Refine
2. Click **Download Model** - downloads Qwen 2.5 1.5B Instruct (~880 MB) once
3. A green "Ready" checkmark appears when the model is cached

No additional software required. The model downloads to `~/Library/Caches/huggingface/hub/` and runs on Apple Silicon GPU via MLX.

**External Server mode:**

Your dictated text is sent to the server you enter here.

1. Select **External Server** in Settings > AI Refine
2. Choose the **API Format**:
   - **Ollama** - install and run [Ollama](https://ollama.com) and pull a model (e.g. `ollama pull gemma3:4b`). The default server is `http://localhost:11434`
   - **OpenAI-compatible** - LM Studio, LiteLLM, vLLM, llama.cpp, OpenAI, OpenRouter and other servers with a `/v1/chat/completions` endpoint. An API key, if needed, is stored in your Keychain
3. Set the **Server URL** and **Model Name**
4. Click **Test Connection** to verify

**How it works:**

After transcription (and dictionary post-processing), the text is sent to the selected LLM with a cleanup prompt. The refined result is pasted instead of the raw transcription. If refinement fails for any reason, Speak2Giga silently falls back to the original transcription so dictation is never interrupted.

During refinement the menu bar icon shows a **purple sparkles** symbol and the status reads "Refining with AI...".

**Custom prompt:**

The default prompt instructs the model to clean up transcription without adding commentary. You can replace it with anything - for example a prompt that formats output as bullet points, translates to another language, or applies domain-specific corrections. Leave the field empty to restore the default. The prompt is shared between both built-in and external modes.

#### Launch at Login
Toggle this option in **Settings > General**.

#### Quit Speak2Giga
Click the menu bar icon and click "Quit Speak2Giga".

## How It Works

- **CopyLastHotkey** - Global hotkey that copies the latest transcription, registered through Carbon
- **HotkeyManager** - Detects hotkey press/release (hold mode) or double-press (toggle mode) using CGEvent tap
- **AudioCaptureService** - Captures microphone audio at 16kHz mono PCM via AVAudioEngine
- **ModelManager** - Handles model downloading, loading, switching, and dispatching to the active engine
- **WhisperTranscriber** - Runs WhisperKit on-device for speech-to-text (supports streaming and file-based transcription)
- **GigaAMTranscriber** - Runs Sber's GigaAM v4 through Core ML on the CPU and GPU; long recordings are split at pauses
- **ParakeetTranscriber** - Runs FluidAudio/Parakeet on-device for speech-to-text (supports streaming and file-based transcription)
- **DictationController** - Orchestrates the full record → stream → transcribe → refine → paste pipeline
- **DictionaryProcessor** - Post-processes transcription using personal dictionary (alias replacement + phonetic matching)
- **MLXRefiner** - Built-in LLM refinement using MLX (Qwen 2.5 1.5B Instruct); downloads and runs on-device
- **OllamaRefiner**, **OpenAICompatibleRefiner** - External LLM refinement; fall back to the original text on any error
- **LiveTranscriptionPanel** - Floating overlay that displays streaming transcription results in real time
- **TranscriptionHistoryStorage** - Persists transcription history to local JSON (up to 500 entries)
- **TextInjector** - Copies transcription to clipboard, simulates Cmd+V to paste, then restores original clipboard contents

All transcription engines implement a `StreamingTranscriptionEngine` protocol for live transcription, using a custom AVAudioEngine-based sliding-window approach for real-time results. A word-level diff algorithm separates confirmed from unconfirmed text in the overlay.

The selected model stays loaded in memory, so transcription starts right away.

## Tips

- Speak naturally with punctuation inflection - Whisper and GigaAM add punctuation themselves
- GigaAM takes up to 30 seconds at a time. Longer recordings are split at pauses, so pause now and then in long dictations
- First transcription may be slightly slower as the model warms up
- Enable live transcription to see your words as you speak - useful for catching errors early
- Add frequently used names and technical terms to your personal dictionary for better accuracy
- Use aliases for words that are commonly misheard (e.g., add "Kubernetes" with alias "Cooper Netties")
- Try the built-in AI refinement to automatically clean up filler words like "um", "uh", and false starts
- Use toggle mode for longer dictations so you don't have to hold the key down

## Troubleshooting

### Model won't load

1. Open **Settings > Models**
2. Delete the affected model (trash icon)
3. Download it again

A GigaAM download that was interrupted or damaged is discarded, so you can simply start it again.

### How fast is GigaAM on this Mac?

Each pass logs its timing, never the text:

```bash
log show --last 10m --predicate 'subsystem == "io.github.artemc.speak2giga"'
```

### Model shows as downloaded but won't transcribe

Try clicking on the model in **Settings > Models** to reload it. If that doesn't work, delete and re-download the model.

### Accessibility stays "not granted" even though it's switched on

macOS may be keeping a record from an older build with a different signature. Quit Speak2Giga, clear the record, then open the app and grant access again:

```bash
tccutil reset Accessibility io.github.artemc.speak2giga
```

### Hotkey doesn't work after granting permissions

Speak2Giga automatically detects permission changes and starts the hotkey listener. If the hotkey still doesn't respond after granting both Accessibility and Microphone permissions, quit and relaunch Speak2Giga. macOS occasionally requires a restart for CGEvent tap permissions to take effect.

## Known Limitations

- Parakeet model takes ~20-30 seconds to load on first use (compiling neural engine model)
- GigaAM v4 is offered for Russian only, and always processes a full 30-second window, so short phrases take about as long as longer ones
- Uses clipboard for text injection (briefly swaps clipboard contents, then restores them)
- fn key detection requires Accessibility permission
- Only tested on Apple Silicon Macs
- Live transcription streaming accuracy may differ slightly from the final transcription pass

## Tech Stack

- Swift + SwiftUI
- [WhisperKit](https://github.com/argmaxinc/WhisperKit) - Apple's optimized Whisper implementation
- [GigaAM](https://github.com/salute-developers/GigaAM) by Sber (MIT) and its [Core ML port](https://huggingface.co/beshkenadze/gigaam-v4-coreml) by Aleksandr Beshkenadze (MIT) - Russian speech recognition
- [FluidAudio](https://github.com/FluidInference/FluidAudio) - Parakeet speech recognition for Apple Silicon
- [MLX Swift](https://github.com/ml-explore/mlx-swift-lm) - On-device LLM inference for built-in text refinement
- AVFoundation / AVAudioEngine for audio capture and streaming
- CGEvent for global hotkey detection
- Accelerate (vDSP) for audio level analysis

## See Also

- **[Listen2](https://apps.apple.com/us/app/listen-2-reader/id6755753624)** — On-device text-to-speech for macOS. By the author of the original Speak2.

## License

MIT. The original Speak2 is by Zach Swift, who states the MIT license in its README. Licenses of the GigaAM model and its Core ML port are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
