# hallelujahIM Development Guide

How to build, debug, test, and package hallelujahIM, plus notes on the internals. For user-facing documentation see [README.md](README.md) (Chinese) or [README-En.md](README-En.md).

## Build

1. `open hallelujah.xcworkspace` — open the workspace in Xcode, not `hallelujah.xcodeproj`.
2. `command + b` to build.
3. Copy the built input method into `/Library/Input\ Methods/` to test it.

Other build entry points:

- `sh build.sh` — clean Release build, the same one CI runs. It first fetches the pinned librime prebuild via `scripts/get-librime.sh`.
- `sh dev.sh` — local development script.
- `bash package/build-package.bash` — build the .pkg installer.

## Unit tests

`sh unit-tests.sh` — fetches librime (same pinned prebuild) and runs the XCTest suite (workspace scheme `Tests`).

## Code style

`sh format-code.sh` formats every source file under `src/` and `Tests/` with clang-format. Run it before opening a PR.

## Debugging

1. Add `NSLog()` calls at key or suspicious places.
2. When there is no log output at all, check the crash reports — find them with `ls -l ~/Library/Logs/DiagnosticReports/ | grep hallelujah`.
3. Think hard.
4. Use a debug build and `Debug` → `Attach to Process by PID or Name...` in Xcode. It works, but Xcode reacts slowly; set breakpoints at well-chosen places. The heavy hammer, use only as a last resort.
5. Automated tests (improving testability is an ongoing refactoring goal).

## Candidate panel implementation

The candidate panel is drawn by the input method itself instead of the system `IMKCandidates`:

- `src/CandidatePanelState`: a pure navigation state machine with no AppKit dependency — grid expand/collapse, column cycling, row-window scrolling — fully covered by unit tests;
- `src/CandidatePanel`: the `NSPanel` wrapper plus `drawRect` rendering, cursor positioning (below the caret, clamped to the screen), highlight, mouse-click commit, and the annotation (via `ConversionEngine`'s `getAnnotation`) drawn as a built-in bottom gloss row.
- Rime supplies 50 candidates per page (`menu/page_size: 50`). The custom grid displays at most five rows at a time and moves `gridVisibleRowOffset` as keyboard navigation passes an edge. It does not use `NSScrollView` or draw a visible scrollbar; digits still select within the active row.

The grid navigation semantics (first-press expand, four-way navigation, in-row cycling) are inspired by [SwiftType](https://github.com/mgxv/SwiftType/)'s Grid Panel implementation. Thanks [mgxv](https://github.com/mgxv) for the great work!

Pinyin candidate ordering is shared by three components:

- `ConversionEngine` supplies up to three English prefix completions or spelling suggestions for non-pinyin input;
- `PinyinSegmenter` finds the longest fully segmented prefix and checks whether the remaining letters can be pinyin initials;
- `InputController` lets three Rime candidates lead when that prefix is at least three letters and covers at least 70% of the input, the tail is plausible shorthand, and Rime has at least two candidates containing two or more Han characters. Otherwise English candidates lead;
- `PinyinCandidateRows` assembles the selected ordering while preserving the raw-input position, English deduplication, and Rime page indexes.

## Data storage

This input method uses two SQLite databases, queried via FMDB (SQLite wrapper):

1. **English and pinyin dictionary**: `~/Library/Application Support/hallelujah/words_with_frequency_and_translation_and_ipa.sqlite3`
   - `words`: ~140,402 English words with frequency, Chinese translation, and IPA
   - `cedict_pinyin`: pinyin to candidate words (Chinese entries and English glosses), looked up on demand when pinyin is typed in English mode
   - Copied from the app bundle on first launch. The database carries a `PRAGMA user_version`; when the copy in the user directory does not match the bundled one (for example after an upgrade adds a table) it is replaced on startup, stale `-wal`/`-shm` files included
   - English prefix matching is a B-tree range scan over the `word` primary key (`word >= prefix AND word < prefix + U+10FFFF`) with a row limit. `word` is the `PRIMARY KEY`, whose implicit `sqlite_autoindex_words_1` already serves that query, so no extra `idx_word` index is created. `LIKE 'prefix%'` is deliberately avoided: the index is BINARY, so SQLite's LIKE optimization cannot use it and it scanned all ~140k rows.
   - Pinyin candidates are likewise one indexed lookup on `cedict_pinyin`, which stores at most 50 entries per pinyin (the panel's candidate limit), so only strings that can actually be displayed are materialised. This replaces parsing the whole 17 MB `cedict.json` into Objective-C objects (~49 MB resident, measured).

   Schema:

   ```sql
   -- Words table: stores English words, frequency, Chinese translation, and IPA
   CREATE TABLE words (
       word TEXT PRIMARY KEY,
       frequency INT,
       translation TEXT,
       ipa TEXT
   );

   -- Pinyin table: pinyin -> candidates (newline separated, at most 50 each)
   CREATE TABLE cedict_pinyin (
       pinyin TEXT PRIMARY KEY,
       words TEXT
   );
   ```

   The database is generated by `python3 dictionary/build-sqlite.py`: it builds `cedict_pinyin` from `dictionary/cedict.json` and drops the tables and indexes nothing uses. `cedict.json` is only an input to that script and is no longer bundled with the app.

   After changing the database's schema or data, bump both `SCHEMA_VERSION` in `dictionary/build-sqlite.py` and `kWordsDatabaseSchemaVersion` in `src/ConversionEngine.mm`, then regenerate the database. The two must match: otherwise an existing install keeps its old copy and queries against the new tables or data silently return nothing.

2. **Pinyin engine (librime)**: the pinyin input mode is powered by [librime](https://github.com/rime/librime)
   - Uses the luna_pinyin (朙月拼音) schema, Simplified Chinese output by default (OpenCC t2s)
   - Cycle into pinyin mode via right Command key, or via left Shift when the `enableLeftShiftInputModeSwitch` preference is on
   - Schema and dictionary data live in the app bundle at `Contents/SharedSupport/rime-data/`
   - Deployment runs automatically on first launch (artifacts go to `~/Library/Application Support/hallelujah/rime/`)
   - librime is a prebuilt universal library, downloaded and embedded via `scripts/get-librime.sh`
   - Base schema and dictionary data come from the pinned Rime projects listed in `scripts/get-rime-data.sh`; `essay.txt` remains the unmodified rime-essay frequency data
   - `rime-data/cs_ai.dict.yaml` is the `cs_ai.dict.yaml.gz` asset from [mizorewww/rime-qwen-freq v0.4.0](https://github.com/mizorewww/rime-qwen-freq/releases/tag/v0.4.0) (MIT license), with CS/AI term frequencies calibrated offline using Qwen3-14B-Base; no model runs at input time
   - `luna_pinyin.extended.dict.yaml` combines `luna_pinyin` and `cs_ai` through `import_tables`; the fetch script pins the release and verifies the archive's SHA-256 before unpacking it

3. **Substitutions database**: `~/Library/Application Support/hallelujah/substitutions.sqlite3`
   - Stores user-defined Text-Expander substitution rules
   - Manage via the native Preferences window (`src/PreferencesWindowController.m`)
   - Preserved across installs/updates (not overwritten)

   Schema:

   ```sql
   CREATE TABLE substitutions (
       key TEXT PRIMARY KEY,
       value TEXT
   );
   ```

## Benchmarks

See the [benchmarks](benchmarks/) directory:

1. [LMDB vs SQLite](benchmarks/lmdb_vs_sqlite/indexed_sqlite_range_query/)

## DeepWiki

https://www.deepwiki.com/dongyuwei/hallelujahIM

## Contributing

Run `sh format-code.sh` before submitting a PR.
