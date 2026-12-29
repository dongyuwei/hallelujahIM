# hallelujahIM Development Guide

How to build, debug, test, and package hallelujahIM, plus notes on the internals. For user-facing documentation see [README.md](README.md) (Chinese) or [README-En.md](README-En.md).

## Build

Current builds target **macOS 13.5.2+** (`MACOSX_DEPLOYMENT_TARGET` is set explicitly on the project, both app targets and CocoaPods). The Tests target uses macOS 14.0 only to match the XCTest framework build version.

1. `open hallelujah.xcworkspace` — open the workspace in Xcode, not `hallelujah.xcodeproj`.
2. `command + b` to build.
3. For local development, run `sh dev.sh` (installs into `~/Library/Input Methods/` without sudo), or copy the built app into `~/Library/Input Methods/` yourself.

Other build entry points:

- `bash build.sh` — clean Release build using a fresh `/tmp/hallelujah/derived-data` DerivedData directory (avoids overriding `CONFIGURATION_BUILD_DIR`, which breaks Pods search subpaths), then copies `hallelujah.app` to `/tmp/hallelujah/build/release/` for packaging. Fetches the pinned librime prebuild via `scripts/get-librime.sh` and ensures the tinyasr static library via `scripts/get-tinyasr.sh` (Rust/cargo is only invoked on the first tinyasr build — see below).
- `bash scripts/build-asr-variants.sh` — builds four app variants from one compiled base app (builds base via `build.sh` first if missing): `default` (no bundled ASR model; downloaded on demand at runtime), `zh` (bundles `zh.tzf` + `silero_vad.onnx` in `Contents/Resources/asr/`), `en` (bundles `en-es-it-pt.tzf` + VAD; voice uses `en` only), and `both` (bundles both `zh.tzf` and `en-es-it-pt.tzf` + VAD, so Simplified/Traditional Chinese and English all work out of the box with zero model download). Each variant's bundle is re-signed ad-hoc and packaged into `.pkg` only (`APP_PATH` + `OUTPUT_PKG` overrides in `package/build-package.bash`) under `/tmp/hallelujah-variants` (override with `VARIANT_OUT_DIR`).
- `sh dev.sh` (no sudo — running as root is rejected) — local development install into `~/Library/Input Methods/hallelujah.app` for the current user: builds Release incrementally into `$TMPDIR/hallelujah-dev-derived` with standard DerivedData layout, stages and swaps the `.app` via `mv` on the user volume, unregisters other `hallelujah.app` copies from LaunchServices (and force-registers the installed bundle) so DerivedData `/tmp` builds do not create duplicate candidates or steal the IMK connection, then runs `--install` once and `--enable` / `--select` / `--verify` once each. If automatic enablement is not persisted, `dev.sh` prints manual steps and still exits 0 (the install itself succeeded). `dev.sh` also attempts to delete any legacy `/Library/Input Methods/hallelujah.app` copy (best-effort without sudo, then unregisters it from LaunchServices via the non-target path loop); if it is root-owned and remains on disk, `dev.sh` prints a warning with the manual `sudo rm -rf` cleanup command so two physical bundles never silently coexist.
- `bash package/build-package.bash` (no sudo) — build the Release app and produce a per-user `.pkg` in `/tmp/hallelujah-<version>-<sha>.pkg` that installs into `~/Library/Input Methods/` for the installing user (`PKG_POSTINSTALL_ACTION=logout` sets the postinstall conclusion action; `APP_PATH=/path/hallelujah.app` reuses a prebuilt app without rebuilding; `OUTPUT_PKG` and `VERSION` can be overridden via environment).

Dependency pinning: `Podfile.lock` and `Pods/` are committed, CI runs plain `pod install` without deleting the lockfile, and `MDCDamerauLevenshtein` is pinned to an exact git commit. librime prebuild and Rime data scripts verify pinned versions/SHA-256.

## tinyasr static library: build once and reproducibility

`libtinyasr.a` is built **once per machine/toolchain**, cached under gitignored `tinyasr/dist/`, and never rebuilt during ordinary `build.sh`, `unit-tests.sh`, `dev.sh` or Xcode builds unless its cache key changes.

- **One-time command** (also run automatically by `build.sh` / `unit-tests.sh` / `dev.sh`):
  `sh scripts/get-tinyasr.sh`
- **Skip check (fast daily builds)**: before doing any Rust work the script compares `tinyasr/dist/.build-stamp` against `<pinned commit>:<SHA-256 of get-tinyasr.sh>:<rustc --version output>` and runs `lipo -verify_arch arm64 x86_64` on the existing `.a`. On a match it exits in ~70 ms (measured; mostly process spawn) without calling `cargo` and without touching `libtinyasr.a`'s mtime, so incremental Xcode/`dev.sh` builds do not even re-link because of the library.
- **Force rebuild**: `FORCE_TINYASR_REBUILD=1 sh scripts/get-tinyasr.sh` (or delete `tinyasr/dist/`). Editing `scripts/get-tinyasr.sh` or updating `rustc` also changes the stamp and triggers one rebuild automatically.
- **Prerequisites**: `cargo`/`rustc` via rustup; the script ensures targets `aarch64-apple-darwin` and `x86_64-apple-darwin` via `rustup target add` (a no-op once installed). Rust crates are NOT downloaded from crates.io — tinyasr's `Cargo.toml` has an empty `[dependencies]` table (pure Rust std).
- **Reproducible source tree**: the script always extracts source with `git -C <repo> archive 39021c5372df3d311c9968583c60331e03ab097b src include Cargo.toml | tar -x -C tinyasr/src-copy` from a fresh copy directory. Local directories (`TINYASR_SRC_DIR` or sibling `../tinyasr`) are used only as git object databases when they contain that commit — **uncommitted local edits in a sibling checkout never leak into the build**. If the commit object is missing locally, it fetches that exact commit SHA shallowly from `https://github.com/dkaraush/tinyasr.git` into `tinyasr/work` and archives from there.
- **Reproducible build recipe**:
  - tinyasr commit `39021c5372df3d311c9968583c60331e03ab097b`, `--features c-api` (links C API symbols from `src/ffi.rs`; `crate-type` includes `staticlib`).
  - tinyasr's own release profile: `opt-level = 3`, `lto = "thin"`, `codegen-units = 1`, `panic = "abort"`.
  - Built for `aarch64-apple-darwin` and `x86_64-apple-darwin` into `tinyasr/cargo-target/`, merged with `xcrun lipo -create` into `tinyasr/dist/lib/libtinyasr.a` (via `.tmp` + atomic `mv`), header copied to `tinyasr/dist/include/tinyasr.h`. Zero third-party Rust dependencies + fixed profile + `--remap-path-prefix` make clean rebuilds byte-identical given the same `rustc` version (and stamp invalidates on `rustc` upgrade).
- **Linking in Xcode**: both `hallelujah` and `Tests` targets add `libtinyasr.a` to Frameworks and link `-lz`, `-framework Security`, `-framework AVFoundation` (Pods' `-all_load` only adds ~1 MB after dead-strip/LTO).

## Unit tests

`sh unit-tests.sh` — fetches librime if needed, ensures cached tinyasr static lib (built once, skipped on later runs) and the cached `zh` + `tinylid` models for offline ASR/LID tests, then runs `xcodebuild test` on workspace scheme `Tests`.

The test bundle is **standalone** (no `TEST_HOST` / `BUNDLE_LOADER` and no dependency on building `hallelujah.app`): it compiles the non-`main.mm` sources directly and does not launch the input method process. Keep it that way — hosting tests inside `hallelujah.app` used to produce two copies of every `sharedEngine` singleton, initialize librime twice in one process and write to the developer's real Rime profile.

Isolation rules to preserve when adding tests:

- Never touch `~/Library/Application Support/hallelujah` from tests. Construct `ConversionEngine` with `initWithSupportDirectory:bundle:` pointing at a UUID temp directory and pass `[NSBundle bundleForClass:[self class]]` (in a hostless test process `NSBundle mainBundle` is Xcode's `xctest` tool, not `Tests.xctest`). Resources (`sqlite3`, `phonex.js`, `phonex_encoded_words.json`, `rime-data`) are copied into the Tests bundle.
- Use an isolated `NSUserDefaults` suite (`initWithSuiteName:`) and remove its persistent domain in `tearDown`; never read/write `standardUserDefaults` for preference tests.
- Rime tests share one process-initialized `RimeEngine` from `RimeTestSupport` backed by one UUID temp `userDataDir`. `RimeTestSupport` asserts the compiled schema/table/prism artifacts exist after deployment so a failed deployment fails tests immediately instead of falling back to another profile. Each test creates and destroys its own session.
- `InputController` unit tests construct it with `initWithServices:` and drive `handleEvent:client:` with a mock client recording `insertText:` / `setMarkedText:` calls.

Coverage includes pure state machines, panel layout/frame invariants and hit-testing, `InputController` commit/navigation/mode-switch/lifecycle behavior, conversion queries, schema version probes, substitutions CRUD/persistence, and real librime integration.

## Code style

`sh format-code.sh` formats Objective-C/C++ headers and sources (`.h`, `.m`, `.mm`) under `src/` and `Tests/` with clang-format (install clang-format yourself beforehand; it does not touch `phonex.js`). Per `AGENTS.md`, after code changes run in order:

```bash
sh format-code.sh
sh unit-tests.sh
bash build.sh
```

## Debugging

1. Stream unified logs from a running input method process:
   `log stream --info --predicate 'process == "hallelujah"'`
   (Errors are also visible with `log show --last 10m --predicate 'process == "hallelujah"'`.)
2. The input method menu shows `Version:` (`build-<sha>` plus `-dirty` for local uncommitted builds) and `Built:` timestamps so a reported build can be matched to a commit.
3. Crash reports: `ls -lt ~/Library/Logs/DiagnosticReports/ | grep hallelujah`.
4. librime logs go to `$TMPDIR/hallelujah.rime.log/` (`min_log_level` is `ERROR` by default; raise it temporarily in `RimeEngine.mm` when debugging Rime deployment/schema issues).
5. In Xcode use `Debug` → `Attach to Process by PID or Name...` and enter `hallelujah`. Test manually in a **newly launched** TextEdit.app: existing host apps may keep a stale input-method connection and fail to activate a freshly installed bundle.
6. Inspect preferences with `defaults read github.dongyuwei.inputmethod.hallelujahInputMethod`.

## Architecture and dependency injection

`src/main.mm` starts application state in a fixed order:

1. Handle CLI modes early (without loading dictionaries), modeled on Squirrel's TIS steps. The declared input source ID `kSourceID` is the `Input Mode` entry (`$(PRODUCT_BUNDLE_IDENTIFIER).mode` from `ComponentInputModeDict` in `Info.plist`); declaring an Input Mode matters because modern macOS input menus list `KeyboardInputMode` / `KeyboardLayout` items rather than bare `KeyboardInputMethod` parents. `--install` calls `TISRegisterInputSource` once (bundle must be inside `/Library/Input Methods/` or `~/Library/Input Methods/`); `--enable` finds matching target-bundle refs in an unfiltered `TISCreateInputSourceList(NULL, true)` and calls `TISEnableInputSource` only if not already enabled; `--select` calls `TISSelectInputSource` once if enabled and select-capable; `--verify` is a read-only check that `TISCreateInputSourceList(NULL, false)` contains exactly one enabled target mode entry; `--deactivate` disables/deselects. Scripts run each step once in fresh short-lived processes and never `killall cfprefsd`. On macOS 26+, `com.apple.inputsources` is protected by private entitlements (`com.apple.private.security.storage.inputsources`), so unnotarized/ad-hoc builds often fail to persist third-party enablement (`TISEnableInputSource` returns 0 in-process while the persistent enabled list never changes); durable registration for user-domain installs happens via the login scan (log out/in) and unnotarized bundles may still require manual `+` addition. Only Developer ID signing + Apple notarization reliably clears macOS 26+ registration restrictions.
2. Create `InputServices.sharedServices`: owns the `NSUserDefaults` (`HIMRegisterDefaultPreferences` registers defaults), one `ConversionEngine`, one `RimeEngine`, and the single process-wide `CandidatePanel`.
3. Apply saved grid columns/skin and load the `PreferencesMenu` nib (creating `InputApplicationDelegate`).
4. Queue `startRimeEngineIfEnabled` on the main queue for when the run loop starts. librime deployment/maintenance is intentionally synchronous on the main queue for now, followed by `warmUpSession` so the first session schema load does not land on the first pinyin keystroke.
5. Create `IMKServer` last, once preferences, services and menu exist, then run `NSApplication`.

There are no C globals shared via `extern` for engine/panel/preferences. `InputController` holds four strong properties (`preferences`, `conversionEngine`, `rimeEngine`, `candidatePanel`) configured from `InputServices`; preference keys are string constants in `src/PreferenceKeys.h`.

### Composition, modes and lifecycle

- Three `InputMode` values cycle on modifier release: `HallelujahEnglish` → `Pinyin` → `RawEnglish`. `ShouldSwitchInputModeOnFlagsChanged` (`src/InputModeSwitch.h`) masks `modifierFlags` to Command/Shift only, so an active Caps Lock or Function flag does not block mode switching; holding Shift/Command with an intervening key down does not switch.
- Switching away from `HallelujahEnglish` with buffered text commits it without an extra trailing space; switching away from Pinyin flushes Rime's raw input as plain text. If `enablePinyinInput` is off, cycling skips Pinyin.
- Inline preedit deduplication uses `MarkedTextState` (`isCurrentForAttributedString:...` compares the full attributed string and selection range, so converted-range style changes are never skipped). `forgetMarkedText` is called on commit/reset so a repeated string after commit is still delivered.
- `ESC`, `deactivateServer:` (focus loss, discarding uncommitted composition) and backspace down to an empty English buffer explicitly clear the client's marked text with an empty attributed string. `InputController` does not rely on `IMKInputController`'s `cancelComposition` / `originalString:` state, because preedit is managed directly via `setMarkedText:`.
- `InputController` `dealloc` calls `destroySession:` on its `_rimeSession`; `RimeEngine.shutdown` cleans up all remaining sessions on orderly app exit.
- Legacy `IMKCandidates` callbacks (`candidateSelectionChanged:`, `candidateSelected:`, `candidates:` pull callback) are gone; selection commits go through `CandidatePanelDelegate` (`candidatePanel:clickedIndex:`), digits, Space, and Enter.

### Voice input (tinyasr)

- Voice input is **off by default** (`enableVoiceInput` in `PreferenceKeys.h`); `voiceInputLanguage` (default `en`) accepts `auto` (Auto-detect language) or any of the **94 canonical language codes** from `VoiceLanguageCatalog` (covering 75 languages and script/dialect variants across tinyasr's model packs). Downloads always default to `voiceDownloadSource = auto` (probe + automatic failover + 2 backoff retries; `mirror`/`github` only via `defaults write`, never exposed in the UI). **Configured only in the Preferences window** (enable checkbox, language popup listing `Auto-detect language` + 94 names A–Z, model status line, download/cancel buttons and progress bar — no download source popup). Model downloads are available directly in Preferences too: switching language (or enabling voice) with a missing model starts a 0.8 s debounced auto-download **only when `enableVoiceInput` is YES** (avoids surprise downloads while browsing), `Download Model` starts immediately, `Cancel` cancels, and a progress bar + percentage status label show progress/cancel state. Downloads and progress/completion callbacks always run on the main queue in UI; a monotonically increasing `_voiceDownloadSeq` invalidates callbacks from superseded/cancelled downloads so they never overwrite current UI. First voice use via Right Option still auto-downloads any missing model independently. The input-method menu has **no voice items by design**: an earlier custom `Voice Input` menu hit IMK menu-serialization crashes (`hidden=YES` items crash `_copySynchronizedActions:`) and command-dictionary action routing/sync complexity, so it was removed to keep one source of truth. `VoiceModelManager` always delivers `completion` on the main queue (off-main completions previously caused AppKit `NSWMWindowCoordinator` main-thread `SIGTRAP` in `VoiceInputPanel`). Every session still passes exactly ONE language code to `tinyasr_session_new` (no code-switching). `VoiceInputService` is lazily owned by `InputServices`.
- `InputController` triggers on a solo Right Option release (`HIMVoiceTriggerHandleEvent` in `src/VoiceInputSupport.h`): keyCode 61 `FlagsChanged` press/release within **0.6 s** (`event.timestamp` delta), with no intervening `KeyDown`/`KeyUp` or other modifier `FlagsChanged`, and no `Command`/`Shift`/`Control`/`Function` flag present in `modifierFlags` at press or release (`CapsLock` ignored). Holding another modifier before pressing Right Option, pressing Option+character, or holding Right Option for a long press therefore never triggers voice. ESC cancels active voice; mode cycling and `deactivateServer:` stop and finish it.
- `VoiceAudioCapture` (`AVAudioEngine` input tap + `AVAudioConverter`) converts to 16 kHz mono Float32 PCM and computes RMS on a serial handler queue; tap callbacks never run ASR inference. `TinyAsrEngine` (`src/TinyAsrEngine.mm`) wraps `libtinyasr.a` (including `tinylid_*` from `tinylid.h`) on one serial `USER_INITIATED` queue with `dispatch_apply_f` as the parallel pool for both ASR and tinylid, keeps **at most 1 `tinyasr_models`** in RAM (old model freed before loading another path; ASR model and `TinylidModel` freed on `_queue` when session finishes/cancels or under system memory pressure — tinylid is also freed as soon as an ASR session starts), and parses the JSON event arrays before dispatching them to the main queue.
- Output flow & HUD: `VoiceInputPanel` (non-activating `NSPanel`, single-line 36 pt full-pill capsule `cornerRadius = 18` centered at screen bottom + 72 pt margin) draws with the **matrix** candidate skin palette (`CandidateTheme themeForSkinID:@"matrix"`, solid bg `#1B2530`, `pill` `#26343F` border, `wordActive` `#2BE4C0` green-highlight text for committed/status (partial & placeholder at ~0.78–0.85 alpha of the same green), `number` `#7E8D9B` waveform ticks, 14 pt medium font matching `CandidatePanel`). Recording state draws a left tangerine-orange glowing orb (`tangerine` skin `wordActive` `#F2740B`, pulsing with mic level, pure visual indicator — no buttons) plus a right-to-left scrolling dense fine waveform (`HIMVoiceWaveformView`, `1.5 pt` bars at `4.5 pt` pitch behind text, 30 fps main-runloop timer stopped on hide) and a single-line tail-follow transcript (`HIMVoiceTranscriptTailOffset`, leading 14 pt + trailing 10 pt fade mask, `#1B2530` halo shadow for readability over ticks). Non-recording states hide waveform and show accent orb + status text (with a matrix-colored hairline progress bar when `progressFraction` is set). `ignoresMouseEvents` is always `YES` — voice is controlled solely by Right Option (start/stop) and Esc (cancel), never stealing clicks from host apps. Only tinyasr `commit` words are sent to `insertText:replacementRange:` (with cross-batch space continuation tracked in `_lastInsertedContext`); `finishSessionForToken:` emits the final `commit` words before its completion hides the HUD. `tinypar` is intentionally **not** loaded so no `replace` events can arrive after text has been inserted. All session callbacks carry a monotonically increasing `sessionToken` so events from a cancelled session are dropped. Sound cues (`VoiceSoundFeedback`) synthesize three two-note chimes into 16-bit 44.1 kHz WAV data in memory at init (~0.15 ms total) and play them with cached `AVAudioPlayer` instances on a dedicated serial queue (`warmUp` pre-creates and `prepareToPlay`s players on that queue at init, skipped under XCTest; cached `play` is ~0.01 ms): start chime on mic permission grant during model loading, stop chime in `stopAndFinish` after audio capture has stopped (never fed back into ASR), error chime on `failWithStatus`. Enabled by default via `voiceSoundEnabled` (no Preferences UI toggle; `defaults write` override only).
- `VoiceModelManager` looks for uncompressed `.tzf`/`.onnx` files first in bundle `Resources/asr/` and then in `~/Library/Application Support/hallelujah/asr/` (exact uncompressed byte-size match required). Missing files are downloaded as `.gz` from `hf-mirror.com` (`TelegramMessenger/TinyASR` pinned revision) and/or `raw.githubusercontent.com` (`dkaraush/tinyasr` pinned commit), decompressed with zlib, and verified by SHA-256 + byte size of the **uncompressed** bytes. `auto` mode races both sources with a fixed **1.8 s throughput probe** (compares bytes downloaded over the window, avoiding small-burst false winners on CDN edge caches) and picks the higher-throughput source; downloads support per-source `.part` Range resume (HF and GitHub `zh.tzf.gz` gzip bytes differ), switch source after 15 s without data or <100 KB/s over an 8 s window measured after first byte, and reorder remaining files' source priority (failed source to back, working source to front). Resumable `.part` files for different sources are never mixed. `ensureModelFiles:label:...` downloads arbitrary catalog files (used for `tinylid.bin` and specific `.tzf` packs); `VoiceLanguageCatalog` provides uncompressed SHA-256 and size for all 38 `.tzf` models, `silero_vad.onnx`, and `tinylid.bin` (language codes were verified by querying `tinyasr_lang` on every model).
- Auto-detect flow (`voiceInputLanguage == "auto"`): downloads only VAD + `tinylid.bin` upfront (`tinylid_detect` with VAD configured and `candidates` = `voiceAutoCandidates` CSV (default `"zh-Hans,en"`, max 2 codes; configured via two dropdowns in Preferences shown only when `auto` is selected — Language 1 of 94 codes, Language 2 `None` or 94 codes, with swap on duplicate and dedupe + cap 2 in `VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:`). Because `tinylid` is restricted to these 1–2 candidates, auto-detect never downloads models outside the chosen 1–2 languages), runs staged checks at 2.5 s audio (`p >= 0.70`), 5 s (`p >= 0.60`), 8 s (accept best; no-speech status 0 waits without advancing stage), then downloads the detected language's `.tzf` if missing **while the microphone continues recording into `_detectBuffer`** (capped at 90 s). Once the session is created, `_detectBuffer` is detached, enqueued via `pushBufferedPCMData` and `_state` set to Recording all inside the same `@synchronized` lock (snapshot taken at handoff time, not at download completion, so audio recorded during model loading is also replayed), so the serial ASR queue receives replay audio strictly before live mic frames (no lost or duplicated audio). HUD status shows `Listening… (<language name>)`.
- `NSMicrophoneUsageDescription` is in `Info.plist`. Permission uses `AVCaptureDevice` audio authorization; microphone is released immediately on stop/cancel. Note ad-hoc dev builds re-signed on each rebuild can lose TCC microphone grants (reset with `tccutil reset Microphone github.dongyuwei.inputmethod.hallelujahInputMethod`).

### Candidate panel

- `CandidatePanel` is an `NSPanel` wrapper around `CandidatePanelContent` (drawing) and `CandidatePanelState` (pure grid navigation state machine, no AppKit).
- Public updates go through `-updateCandidates:annotation:atClient:` (one measure/resize/reposition pass; `annotation == nil` leaves the current gloss unchanged — `reset` clears it with `annotation:@""`), plus `setAnnotation:` for highlight-gloss changes, `gridMove*` and `hide`.
- Rime supplies 50 candidates per page. Grid columns are 5–9 (default 7); at most five rows are rendered at once, with `gridVisibleRowOffset` scrolling the window and no drawn scrollbar. Column widths fit only the visible rows and reserve a number gutter on every cell. Horizontal navigation only redraws (it does not invalidate width caches); vertical moves/scroll invalidate layout caches and re-fit the frame.
- Hit testing (`CandidatePanelContent -indexAtPoint:`) returns `NSNotFound` for the footer area and outside the grid bounds, so clicking the translation footer never commits a candidate.
- Positioning uses `CandidatePanelOriginForCursorRect(cursorRect, panelSize, visibleFrame)` (pure function) and the `NSScreen` containing the cursor rect rather than always `NSScreen.mainScreen`. Frame size and origin updates are skipped when unchanged.

### Pinyin candidate ordering

Pinyin candidate ordering is shared by three components:

- `ConversionEngine` supplies up to three English prefix completions or phonex/spell-checker spelling suggestions for non-pinyin input;
- `PinyinSegmenter` finds the longest fully segmented syllable prefix and checks whether remaining letters can be pinyin initials;
- `InputController` (`rimeUpdate:`) lets up to three Rime candidates lead when the complete prefix is at least three letters, covers at least 70% of the input, the tail is plausible shorthand, and `HasStrongChineseCandidates` finds at least two candidates with two or more Han characters. Otherwise English rows lead;
- `PinyinCandidateRows` assembles the row list, raw-input position and Rime page index mapping. Rows are rebuilt only by the input method's row model, and the pinyin panel passes `annotation:nil` so English glosses stay hidden.

## Conversion and suggestion pipeline

`ConversionEngine` (`src/ConversionEngine.mm`) has two distinct suggestion contracts — they share phonex encoding and ranking but intentionally keep different result lists:

- **Shared phonex ranking** (`phonexWordsForInput:`): phonex bucket from `phonex_encoded_words.json` (preloaded once on a background utility queue at engine creation; skipped until ready) ranked by `MDCDamerauLevenshtein` distance ≤ 3. `phonexEncode:` uses a single main-thread `JSContext` / `JSValue` (`phonex.js`); JavaScriptCore values stay on their creating thread.
- **English-mode fallback** (`getSuggestionOfSpellChecker:`): called by `getCandidates:` when `wordsStartsWith:` is empty. Returns `NSSpellChecker` guesses first plus up to four phonex suggestions when phonex has matches (or the raw spell-checker array when it does not). Exact outputs of this merge are pinned by existing unit tests.
- **Pinyin-mode English spelling rows** (`spellingSuggestionsForNonPinyinInput:`): only for non-pinyin letter strings of five or more letters; takes phonex suggestions excluding the typed string first, then fills up to three total with non-duplicate `NSSpellChecker` guesses. Prefix completions (`englishCandidatesForNonPinyinInput:`) only run for non-pinyin letter strings of four or more letters and put an exact dictionary word first.

Per project decision, **`NSSpellChecker` remains synchronous on the main thread and no suggestion cache or async generation pipeline is added** in this refactor. `phonex` dictionary JSON preload remains in the background as before.

## Rime wrapper

- `RimeEngine` is an instance wrapper around `rime_get_api()` (no `sharedEngine` singleton); `InputServices` owns the app's instance and tests own a separate instance via `RimeTestSupport`. librime itself is process-global, so only one instance per process may call `startWithSharedDataDir:` — `RimeTestSupport` is the single starter in tests.
- `contextSnapshot:` performs **one `get_context`** and returns `RimeContextSnapshot` (`preedit`, UTF-16 `selStart`/`selLength`/`caretPos` computed from UTF-8 byte offsets in one scan, `rawInput`, `page`, `NSArray<NSString *>` candidates, `highlightedIndex`). `rimeUpdate:` uses it for the per-keystroke refresh. Individual accessor methods remain for tests/focused callers; `candidates:` still returns `RimeCandidateItem` for those callers.
- Before `startWithSharedDataDir:`, all session calls are safe no-ops returning empty/zero values (pinyin is opt-in and IMK calls `deactivateServer:` in English mode too).

## Data storage

Two SQLite databases accessed via FMDB, all result sets explicitly closed/exhausted:

1. **English and pinyin dictionary**: `~/Library/Application Support/hallelujah/words_with_frequency_and_translation_and_ipa.sqlite3`
   - `words`: ~140,402 English words with frequency, Chinese translation, and IPA (`word TEXT PRIMARY KEY`, `sqlite_autoindex_words_1` serves lookups; redundant `idx_word` and unused `ngrams` are dropped by the build script).
   - `cedict_pinyin` (`pinyin TEXT PRIMARY KEY, words TEXT`): newline-separated candidates pre-capped at 50 per pinyin by `dictionary/build-sqlite.py`, replacing the old 17 MB `cedict.json` parse.
   - The bundle copy is a read-only source of truth. On startup the copy in Application Support is replaced whenever `PRAGMA user_version` differs from `kWordsDatabaseSchemaVersion` (stale `-wal`/`-shm` deleted first); the app only issues SELECTs against it. `PRAGMA user_version` probe opens read-write on purpose so a WAL database can create `-shm`.
   - Prefix lookup is a B-tree range `word >= ? AND word < prefix+U+10FFFF ORDER BY frequency DESC, word ASC LIMIT ?` (LIMIT bounds the temp sorter). `getAnnotation:` fetches `translation` and `ipa` in one query per highlighted candidate (IPA shown only for words longer than 3 characters, translation separated by `|`, joined for the footer with ` · `).
   - Tests can point `initWithSupportDirectory:bundle:` at an isolated directory. If changing schema or data, bump **both** `SCHEMA_VERSION` in `dictionary/build-sqlite.py` and `kWordsDatabaseSchemaVersion` in `src/ConversionEngine.mm`, then regenerate the DB.

2. **Substitutions database**: `~/Library/Application Support/hallelujah/substitutions.sqlite3`
   - Schema: `CREATE TABLE substitutions (key TEXT PRIMARY KEY, value TEXT)` — `key` primary key index serves exact lookups/deletes.
   - Keys are normalized to lowercase on write and on load, so shortcuts match case-insensitively. `addSubstitution:value:` uses `INSERT OR REPLACE` and refreshes the in-memory `self.substitutions` dictionary; `allSubstitutions` returns that dictionary without a redundant SELECT.

3. **Pinyin engine (librime)**: bundled schema/dictionaries in `Contents/SharedSupport/rime-data/`, compiled artifacts and `luna_pinyin.userdb` in `~/Library/Application Support/hallelujah/rime/`.
   - Uses `luna_pinyin` with `translator/dictionary: luna_pinyin.extended` (luna_pinyin + pinned `cs_ai` CS/AI term dictionary via `import_tables`), OpenCC `t2s` Simplified Chinese, `menu/page_size: 50` (`rime-data/default.custom.yaml`, `luna_pinyin.custom.yaml`).
   - librime is a prebuilt universal dylib fetched by `scripts/get-librime.sh` (pinned release + SHA-256, ad-hoc re-signed for embedding). Base Rime data files come from pinned commits in `scripts/get-rime-data.sh`.

The package is built with `pkgbuild --component ... --install-location "Library/Input Methods"` (relative path) wrapped by `productbuild --distribution package/Distribution`, whose `<domains enable_anywhere="false" enable_currentUserHome="true" enable_localSystem="false"/>` restricts installation to the current user's home domain (`~/Library/Input Methods/`). This means neither building nor installing the pkg needs root/sudo, and pkg ownership resolves to the installing user. `package/scripts/preinstall` stops running `hallelujah` processes (SIGTERM grace period, SIGKILL fallback) before Installer unpacks payload over the bundle. `package/scripts/postinstall` removes any legacy `/Library/Input Methods/hallelujah.app` copy to avoid duplicate TIS entries (or, when non-root cannot delete the root-owned old bundle, unregisters it from LaunchServices as the target user and prints a warning with the manual `sudo rm -rf` command), ensures user ownership of the app and refreshes the dictionary copy, then runs `--install` once plus `--enable`/`--select`/`--verify` once each via `as_target_user` (uses `sudo -u` with the user's `HOME` when `postinstall` runs as root, never running `--install` as root). It never runs `--deactivate` on upgrades, never `killall -HUP cfprefsd`, and does not kill `TextInputMenuAgent`/`imklaunchagent`. If TIS registration fails or auto-enablement is not persisted, `postinstall` prints guidance to log out/in or add manually in System Settings and exits 0 so Installer does not report a failed install for a bundle that is already installed on disk. Set `PKG_POSTINSTALL_ACTION=logout` when building the pkg to have Installer request a logout after installation (useful on macOS 26+ where login scan persists registration).

## Benchmarks

See the [benchmarks](benchmarks/) directory: [LMDB vs SQLite indexed range query](benchmarks/lmdb_vs_sqlite/indexed_sqlite_range_query/). Historical one-off performance reviews in local `agent-docs/` predate several landed changes (cedict SQLite migration, `idx_word` removal, batched panel layout, marked-text dedup) and are not current references; prefer measuring against `HEAD` with `os_signpost` on `handleEvent:` / `ConversionEngine` / `CandidatePanel`.

## Contributing

1. `sh format-code.sh`
2. `sh unit-tests.sh`
3. `bash build.sh`

CI uses one `macos-latest` `build` job per push (workflow `concurrency` cancels superseded runs on the same ref to avoid queuing extra macOS jobs). It runs `pod install` and unit tests (including tinyasr static-lib tests with the pinned `zh` model), then a Release build on non-master refs. On `master` the same job builds one base Release app and publishes four variants (`default`, `zh`, `en`, `both`), each as a `.pkg` (4 assets total), to the `build-<sha>` prerelease (job-level `contents: write`; `GH_TOKEN` is only passed to the release step), so each master push only requests one macOS runner. Model downloads in `scripts/fetch-asr-models.sh` verify the SHA-256 of the uncompressed files.
