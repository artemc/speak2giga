# Developing Speak2Giga

## Build from source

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

## Run

```bash
open build/Speak2Giga.app
```

### Accessibility for a build from source

**Option A:** Add Speak2Giga directly
1. Open **System Settings > Privacy & Security > Accessibility**
2. Click the **+** button
3. Press **Cmd+Shift+G** and navigate to `build/Speak2Giga.app`
4. Select Speak2Giga and enable it

**Option B:** Enable Terminal (easier for development)
1. Open **System Settings > Privacy & Security > Accessibility**
2. Find **Terminal** in the list and toggle it **ON**
3. This allows any app run from Terminal to use accessibility features

## Tests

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

## Tech Stack

- Swift + SwiftUI
- [WhisperKit](https://github.com/argmaxinc/WhisperKit) - Apple's optimized Whisper implementation
- [GigaAM](https://github.com/salute-developers/GigaAM) by Sber (MIT) and its [Core ML port](https://huggingface.co/beshkenadze/gigaam-v4-coreml) by Aleksandr Beshkenadze (MIT) - Russian speech recognition
- [FluidAudio](https://github.com/FluidInference/FluidAudio) - Parakeet speech recognition for Apple Silicon
- [MLX Swift](https://github.com/ml-explore/mlx-swift-lm) - On-device LLM inference for built-in text refinement
- AVFoundation / AVAudioEngine for audio capture and streaming
- CGEvent for global hotkey detection
- Accelerate (vDSP) for audio level analysis
