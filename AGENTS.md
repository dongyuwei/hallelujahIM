# AGENTS.md

## Build, test, and verify

After any code change (excludes documents and markdown-only edits), run in order and ensure all pass before committing:

```bash
sh format-code.sh
sh unit-tests.sh
bash build.sh
```

Do not override `CONFIGURATION_BUILD_DIR` when invoking `xcodebuild` (it breaks Pods header search paths); pass `-derivedDataPath` instead. Do not `sudo codesign --force` over Developer ID signatures or strip entitlements/hardened runtime.

Key entry points:
- `bash build.sh` — clean Release build; app copied to `/tmp/hallelujah/build/release/hallelujah.app`. Requires Rust/cargo (via rustup) on the FIRST tinyasr build only; `scripts/get-tinyasr.sh` caches universal `libtinyasr.a` in `tinyasr/dist/` keyed by stamp (pinned commit + script SHA + rustc version + `scripts/tinyasr-Cargo.lock` SHA, built with `--locked`) and skips Rust compilation on subsequent calls in milliseconds.
- `sh unit-tests.sh` — XCTest suite (headless, must not touch real user Rime/dictionary data or trigger microphone permission prompts). Fetches the pinned tinyasr static library and the `zh` and `tinylid` models (`scripts/fetch-asr-models.sh zh lid`) into gitignored `tinyasr/` for offline ASR tests.
- `bash scripts/build-asr-variants.sh` — from one built base app (or `APP_PATH`), produces four `.pkg` variants in `/tmp/hallelujah-variants`: `default` (no bundled model; on-demand download), `zh` (bundles `zh.tzf` + VAD), `en` (bundles `en-es-it-pt.tzf` + VAD), `both` (bundles both `zh.tzf` and `en-es-it-pt.tzf` + VAD). CI has mutually exclusive `macos-latest` jobs so each trigger requests at most ONE macOS runner (avoiding runner queue overload): `build` (`permissions: contents: read`) runs on every `pull_request` (no `paths-ignore` so a required `build` check always reports a status back to the PR Checks/merge box) and on `push` to non-master refs (ignoring `**.md`/`LICENSE`/`snapshots/**` on push), running unit tests and `bash build.sh`. `release` (`permissions: contents: write`) runs only on `master` push in that single job: unit tests, base Release build, all 4 variants (4 `.pkg` assets) and prerelease upload (`GH_TOKEN` only passed to the release step). `concurrency` cancels superseded runs per workflow+ref except on `master` (`cancel-in-progress: ${{ github.ref != 'refs/heads/master' }}`, never cancelling an in-progress release upload); tinyasr cache key includes `rustc --version`.
- `sh dev.sh` (no sudo) — local install into `~/Library/Input Methods/hallelujah.app` only; unregisters stale LaunchServices `hallelujah.app` paths outside the install target.
- `bash package/build-package.bash` (no sudo) — per-user `.pkg` installing into `~/Library/Input Methods` (`PKG_POSTINSTALL_ACTION=logout` to request logout on conclusion; `APP_PATH=...` to skip rebuild).

When modifying any of these flows or conventions, update `AGENTS.md` and `dev-guide.md` to match.

## Input source installation & macOS 26+ caveats

- Default install target is per-user `~/Library/Input Methods/`, no sudo. Keep scripts non-interactive (no implicit sudo prompt); if a legacy root-owned `/Library/Input Methods/hallelujah.app` cannot be deleted, warn with a manual `sudo rm -rf` command.
- TIS registration via `TISRegisterInputSource` is transient until the login scan (logout/login); never run `killall cfprefsd` around registration, as it wipes transient registrations.
- Do not trust in-process TIS `IsEnabled` / `TISSelectInputSource` / `--verify` alone as proof that an input method appears in the menu bar or System Settings. Always verify in a fresh process and against actual menu / System Settings state.
- Unnotarized (ad-hoc) builds on macOS 26+ commonly fail to persist auto-enablement (`com.apple.inputsources` is entitlement-protected). Manual removal/re-add or logout/login may be required; document this honestly instead of adding unbounded retry loops.

## Comments and style

Keep only necessary comments: concise and to the point; delete stale or non-essential comments.

## Commits

- Commit message should be concise and to the point.
- Only commit or push when explicitly asked by the user.

## Database design

Schema design should fully consider query patterns and include appropriate indexes.

## Voice input (tinyasr)

- Off by default (`enableVoiceInput = NO`). Configured ONLY in the Preferences window (enable checkbox, language popup, model status, Download Model / Cancel buttons + progress bar); the input-method menu (`InputApplicationDelegate` / `PreferencesMenu.xib`) intentionally has NO voice items (avoiding IMK menu serialization/dispatch pitfalls). Start/stop is via Right Option shortcut only; ESC cancels. Language (`voiceInputLanguage`, default `en`) offers `auto` (Auto-detect via tinylid) plus all 94 canonical language codes from `VoiceLanguageCatalog` (covering all 38 tinyasr `.tzf` models' non-redundant groups). Each tinyasr session still recognizes exactly ONE language (no code-switching); variants like `zh-Hans`/`zh-Hant` share `zh.tzf`.
- Shortcut: solo tap of Right Option (keyCode 61) within 0.6 s on release. Must have no intervening `KeyDown`/`KeyUp`/mouse down (left/right/other; `recognizedEvents` includes mouse-down masks so ⌥-click/⌥-drag never triggers)/other modifier `FlagsChanged`, and no Cmd/Shift/Control/Function flag held at press or release (Caps Lock ignored) — `HIMVoiceTriggerHandleEvent` in `src/VoiceInputSupport.h`. ESC cancels active voice and resets the trigger state (releasing a held Option after ESC does not restart). Typing any non-ESC `KeyDown` while voice is active cancels the session tail (state goes Idle synchronously so no late `insertText:` can clobber marked text) and still lets that key compose normally. Mode cycling and `deactivateServer:` use `stopAndFinish` (intentionally keeping the final dictated tail on client deactivation).
- HUD (`VoiceInputPanel`, non-activating `NSPanel`, `hidesOnDeactivate = NO` so app deactivation cannot hide it mid-session, full-pill 36 pt single-line capsule with `cornerRadius = height/2` docked bottom-center at `visibleFrame.origin.y + 72`): uses the candidate panel **matrix** skin palette (`CandidateTheme` `matrix`: solid bg `#1B2530`, border/pill `#26343F`, text green highlight `wordActive` `#2BE4C0` — partial/placeholder slightly dimmed — plus `#7E8D9B` waveform ticks, font 14 medium). Recording state has a left tangerine-orange glowing orb (`tangerine` skin `wordActive` `#F2740B`, pulses with mic level; visual indicator, NOT a button), a dense fine waveform (`1.5 pt` bars, pitch `4.5 pt`) scrolling behind text, and single-line tail-follow text with leading+trailing fade mask and `#1B2530` halo shadow for legibility. Non-recording states show orb accent + status text (+ matrix accent hairline progress bar, width `MAX(350, textFit)`). No buttons and `ignoresMouseEvents = YES` always — start/stop is Right Option only, Esc cancels. Fades in/out with generation guard. Only `commit` events from tinyasr are inserted via `insertText:` (do not load `tinypar`, which can emit `replace` events); commit clears `_partialText` and context/preview trims never split UTF-16 surrogate pairs.
- Sound cues (`VoiceSoundFeedback`): two-note chimes synthesized into 44.1 kHz 16-bit mono WAV in memory (~0.15 ms once for all 3 at init; start 587→880 Hz, stop 740→1175 Hz, error 330→220 Hz; squared-sine envelopes), played with cached `AVAudioPlayer`s on one serial queue. `warmUp` pre-creates and `prepareToPlay`s players on that serial queue on first voice start (not at service init, so opening Preferences does not warm CoreAudio; skipped under XCTest; cached player reuse costs ~0.01 ms per `play` vs ~7.8 ms `prepareToPlay` per fresh player). Start cue plays only after models are ready (in `ensureModelsForLanguage` completion success, before auto-detect capture or session start), never before a long model download; stop cue plays AFTER `_audioCapture stop` so it is never recorded; error cue plays in `failWithStatus`. Controlled by `voiceSoundEnabled` (default YES; no Preferences UI toggle — disable via `defaults write ... voiceSoundEnabled -bool NO`).
- Microphone permission needs `NSMicrophoneUsageDescription` (in `Info.plist`); when denied, `VoiceInputService` opens the System Settings Microphone privacy pane and shows a HUD message. All tinyasr session and tinylid calls run on one serial queue (`TinyAsrEngine`); at most ONE ASR model is in RAM at a time (previous model freed before loading a new one, and cached ASR model freed as soon as a session finishes or is cancelled — cold reload measured ~0.11 s on serial queue), and `tinylid` (`tinylid.bin`) is freed once ASR starts or session ends; system memory pressure also drops idle cached models. Downloaded models live in `~/Library/Application Support/hallelujah/asr/` and are verified by SHA-256 + size of the **uncompressed** bytes (`VoiceLanguageCatalog` holds hashes for all 38 `.tzf` files, VAD, and `tinylid.bin`; gzip streams can differ between HF and GitHub).
- Model download in Preferences: switching language (or turning voice on with a missing model) schedules a 0.8 s debounced auto-download when `enableVoiceInput` is YES; explicit `Download Model` button starts immediately; `Cancel` cancels; `_voiceDownloadSeq` drops stale callbacks from superseded/cancelled downloads; missing models also auto-download on first voice use via Right Option.
- Download source is **not shown in Preferences** (kept hidden to reduce configuration clutter). `voiceDownloadSource` defaults to `auto` (1.8 s throughput-window probe comparing bytes downloaded between `hf-mirror.com` and GitHub raw), and can still be overridden via `defaults write` to `mirror` (hf-mirror first) or `github` (GitHub first). Failed slow sources are deprioritized; if a file still fails on all sources, the batch retries up to 2 more times after 2 s / 5 s backoff (interruptible by `Cancel` / new download).
- Auto-detect (`voiceInputLanguage == "auto"`): candidate set is `voiceAutoCandidates` (CSV, default `"zh-Hans,en"`), chosen in Preferences via two dropdowns shown only in `auto` mode (1st dropdown: 94 languages; 2nd: `None` + 94 languages so user picks 1 or at most 2; duplicate picks swap). `tinylid_detect` receives ONLY these 1–2 codes in `candidates`, so it never detects or downloads models for other languages. Downloads VAD + `tinylid.bin` first (~5.5 MB gz), buffers mic PCM in a 90 s ring `_detectBuffer` (drops oldest bytes so buffered replay stays contiguous with live audio) while `tinylid_detect` checks the newest 30 s tail (`tinylid_detect` only reads its first 30 s) at staged confidence windows (2.5 s @ 0.70, 5 s @ 0.60, 8 s accept best; silence `status==0` waits without advancing; `status<0` fails immediately via `failWithStatus` instead of looping), downloads the detected language's model while continuing to buffer mic audio, then starts one single-language session and replays buffered PCM before live mic frames (handed off atomically under lock onto `TinyAsrEngine`'s serial queue). Model download cancellation uses an active-request generation ID (`_activeRequestID`/`_workRequestID`) so `cancelDownload` cannot be lost in the dispatch window.

## User notifications and manual testing

- If a step needs user confirmation or manual GUI action, call `say 'please confirm'`.
- When all tasks of the session are finished, call `say 'task finished'`.
- Remind the user to test manual input in a newly launched TextEdit.app window (existing host apps may hold a stale input method connection and not activate the new IME).
