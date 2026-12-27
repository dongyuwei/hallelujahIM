![Platform:macOS](https://img.shields.io/badge/platform-macOS-lightgrey)
![Platform:windows](https://img.shields.io/badge/platform-windows-lightgrey)
![Platform:linux](https://img.shields.io/badge/platform-linux-lightgrey)
![github actions](https://github.com/dongyuwei/hallelujahIM/actions/workflows/ci.yml/badge.svg)
[![License: GPL v3](https://img.shields.io/badge/License-GPL%20v3-blue.svg)](http://www.gnu.org/licenses/gpl-3.0)

# hallelujahIM

hallelujahIM is an English input method for macOS with auto-suggestions, spell check, pinyin-to-Chinese and text-expander features. Current builds require macOS 13.5 or later.

1. The auto-suggestion words are derived from Google's [1/3 million most frequent English words](http://norvig.com/ngrams/count_1w.txt). I have refined this list to 140,402 words, removing nearly all misspelled ones. Candidate words are sorted by frequency.
2. HallelujahIM also functions as a Spell-Checker: when you input an incorrect word, it will suggest the right alternatives.
3. HallelujahIM also serves as a Text Expander: You can define your favorite substitutions on Hallelujah's native Preferences window, such as `{"te":"text expander", "yem":"you expand me"}`. 
4. Instant translation is available as you type words (currently, it only supports English-to-Chinese, but the translation dictionary can be configured later on).
5. Pinyin to English: you can input Hanyu Pinyin and receive the matching English word.
6. Fuzzy phonetic match is another feature. For example, you can input `cerrage` or `kerrage` to get `courage`, and `aosome` or `ausome` to get `awesome`.
7. The right **Command** key cycles through three input modes: intelligent English → Pinyin → traditional English (raw, keys pass straight through to the app) → back to intelligent English. Enabling `Use left Shift to switch input modes` in Preferences makes a tap of the left `Shift` key cycle the same way (off by default; the right `Command` key always works). Holding `Shift` while typing uppercase letters or shortcuts does not switch modes. Pinyin is skipped while it is disabled in Preferences (it is off by default).
8. **Pinyin to Chinese**: Press the right `Command` key to cycle into Pinyin input mode (enable `Enable pinyin (Rime) input` in Preferences first). Type Chinese pinyin and get Chinese hanzi candidates; `space` or a digit key commits the highlighted candidate, `Enter` commits it without a trailing space. The raw pinyin always occupies a configurable candidate position (the 2nd by default, configurable 1st–5th in Preferences); pressing its digit commits the typed input as-is (space follows the commit-word-with-space preference). Non-pinyin input can offer up to three English completions. These lead by default (`book`, `star`), but strong pinyin with a complete prefix of at least three letters covering at least 70% of the input puts three Chinese candidates first (`wend` → 稳定、温度、文档), keeping the English completions after them. Press right `Command` again to cycle back to intelligent English input mode.
9. **Candidate panel skins**: six built-in skins — Matrix (default), Verdant, Carbon, Graphite, Tangerine and Classic — switchable from the `Skin` dropdown in the native Preferences window, applied live. The five colorful skins are cloned from [Remix-Design/Sogou-Input-Skin](https://github.com/Remix-Design/Sogou-Input-Skin)'s open-source design mockups.
10. **Voice input**: powered by the open-source speech recognition model [tinyasr](https://github.com/dkaraush/tinyasr), supporting Chinese, English and many other languages, with automatic language detection. Off by default — enable it and download the model in Preferences, then tap the right `Option` key to start/stop dictation or press `Esc` to cancel. Results are committed directly as they are recognized.

# download and install

1. download releases

- for **macOS 13.5 and later**: https://github.com/dongyuwei/hallelujahIM/releases/latest — download the `.pkg` installer.
- **Legacy release v1.7.2** (for older macOS, without newer features): https://github.com/dongyuwei/hallelujahIM/releases/tag/v1.7.2 — download the `.pkg` installer.
- for macOS 10.9 ~ 10.11 (deprecated): https://github.com/dongyuwei/hallelujahIM/releases/tag/v1.1.1 — install the `.app` manually.
- **Windows**: ported to Windows based on PIME，https://github.com/dongyuwei/Hallelujah-Windows, download the .exe installer.
- Linux：https://github.com/fcitx-contrib/fcitx5-hallelujah, thanks [Qijia Liu](https://github.com/eagleoflqj)！
- Android: https://github.com/dongyuwei/Hallelujah-Android

2. Open the downloaded `.pkg` installer and follow the prompts (installs per-user into `~/Library/Input Methods/` for the installing user without root, and attempts to register/enable/select it). On macOS 26 and later, Apple blocks persistent auto-registration/enablement for **unnotarized** third-party input methods: if Hallelujah does not appear in the input menu right away, **log out and back in** (the login scan persists registration) or add it manually as described in step 3.
3. On macOS 14 and later, go to `System Settings` → `Keyboard` → `Input Sources` → `+` → `English` and add `Hallelujah` if it is not listed yet. Because current builds are **not signed with a Developer ID certificate and not notarized by Apple**, macOS restricts silent persistent registration/enablement; after a first install or upgrade it is normal to need to **log out and back in and remove (`-`) then re-add (`+`) Hallelujah once** in Input Sources.
4. Switch to Hallelujah from the input menu.

> **Legacy install location (`/Library/Input Methods`):** Older releases installed into the system-wide `/Library/Input Methods/hallelujah.app`; new builds install per-user into `~/Library/Input Methods/`. Scripts remove or unregister the old system copy when possible and print a warning if it is root-owned and still left behind. If both copies coexist (causing duplicate menu entries), remove the old one manually with `sudo rm -rf "/Library/Input Methods/hallelujah.app"`.

> **⚠️ Note:** Because this app is not distributed through the App Store and is not signed/notarized with a Developer ID, macOS will show a security warning when you open the .pkg installer. How to get past it depends on your macOS version:
> - macOS 14 and earlier: right-click the hallelujah .pkg installer and choose `Open` to start the installation.
> - macOS 15 (Sequoia) and later: the right-click `Open` trick no longer works. Open `System Settings` → `Privacy & Security`, scroll down to the notice about the blocked installer, and click `Open Anyway`.
> - Alternatively, remove the quarantine attribute in Terminal, then double-click the pkg: `xattr -d com.apple.quarantine ~/Downloads/hallelujah-*.pkg`

> **⚠️ Note:** If the input method isn't added automatically after restarting, go to `System Settings` → `Keyboard` → `Text Input` and add it manually.

# update/reinstall

For normal updates, download and run the latest `.pkg` installer; its postinstall script stops the running input method gracefully, refreshes the bundled dictionary copy and re-registers the input source.

If replacing the `.app` manually instead, terminate it with `pkill -x hallelujah` (without `-9`, so librime and SQLite are not killed mid-write), copy the new bundle to `~/Library/Input Methods/` (or `/Library/Input Methods/` for all users, which needs sudo), then log out and back in if macOS still shows the old bundle.

# Why it's named hallelujahIM?

Inspired by [hallelujah_autocompletion](https://daringfireball.net/2006/10/hallelujah_autocompletion).

# preferences setting

![preference](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/preference.png)

**Sentence capitalization**: Enable `Automatically capitalize sentences` in Preferences (off by default). Intelligent English mode capitalizes the first letter at the start of a document, after a newline, or after sentence-ending punctuation followed by a space. Common abbreviations and pinyin mode remain unchanged; clients that do not provide surrounding text keep the existing behavior.

## Development

Building, debugging, testing, packaging, data storage and implementation notes live in [dev-guide.md](dev-guide.md). Run `sh format-code.sh` before submitting a PR.

## License

GPL3(GNU GENERAL PUBLIC LICENSE Version 3)

## AI Usage Policy / AI 使用政策

The author of this project has **NOT granted Anthropic, PBC or its affiliates—including Claude models, ClaudeBot / Claude-Web crawlers, and training pipelines—any right to access, crawl, index, ingest, train / fine-tune / distill on, evaluate, or benchmark this repository**. The author objects to Anthropic's practices; this statement also constitutes a text-and-data-mining (TDM) reservation (machine-readable version in [ai.txt](ai.txt) at the repo root).

This project is released under GPL-3.0: rights already granted under GPL-3.0 are not affected by this statement. It expresses the author's position and records the author's non-consent with respect to the author's own contributions.

### Thanks to the following projects:

1. [FMDB](https://github.com/ccgus/fmdb), SQLite wrapper for efficient prefix matching queries.
2. [cc-cedict](https://cc-cedict.org/wiki/): `dictionary/cedict.json` is transformed from it and used to build the `cedict_pinyin` table.
3. [librime](https://github.com/rime/librime), the Rime input method engine powering the pinyin mode, together with [rime-prelude](https://github.com/rime/rime-prelude), [rime-luna-pinyin](https://github.com/rime/rime-luna-pinyin) (schema and dictionary), [rime-stroke](https://github.com/rime/rime-stroke) (stroke reverse lookup), [rime-essay](https://github.com/rime/rime-essay) (word frequencies) and [OpenCC](https://github.com/BYVoid/OpenCC) (Chinese conversion). The extended terminology dictionary `rime-data/cs_ai.dict.yaml` comes from the [v0.4.0 release](https://github.com/mizorewww/rime-qwen-freq/releases/tag/v0.4.0) of [mizorewww/rime-qwen-freq](https://github.com/mizorewww/rime-qwen-freq) (MIT license); its CS/AI term frequencies were calibrated offline with Qwen3-14B-Base.
4. [cmudict](http://www.speech.cs.cmu.edu/cgi-bin/cmudict) and https://github.com/mphilli/English-to-IPA
5. [talisman](https://github.com/Yomguithereal/talisman), using its phonex algorithm to implement fuzzy phonics match.
6. [MDCDamerauLevenshtein](https://github.com/modocache/MDCDamerauLevenshtein), using it to calculate the edit distance.
7. [squirrel](https://github.com/rime/squirrel), I shamelessly copied the script to install and build pkg App for Mac.
8. [SwiftType](https://github.com/mgxv/SwiftType/), the grid candidate panel's navigation semantics (first-press expand, four-way navigation, in-row cycling) are inspired by its Grid Panel implementation. Thanks [mgxv](https://github.com/mgxv)!
9. [Sogou-Input-Skin](https://github.com/Remix-Design/Sogou-Input-Skin) by [xiaochun](https://github.com/xiaochunjimmy), the five colorful candidate-panel skins (Matrix, Verdant, Carbon, Graphite, Tangerine) are cloned from its open-source design mockups.
10. [tinyasr](https://github.com/dkaraush/tinyasr), the open-source speech recognition model powering voice input.

### snapshots

![english-grid-h-closed](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/english-grid-h-closed.png)
![english-grid-h](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/english-grid-h.png)
![pinyin-grid-h](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/pinyin-grid-h.png)

### Paid Support

If functional you need is missing but you're ready to pay for it, feel free to contact me. If not, create an issue anyway, I'll take a look as soon as I can.

### Contact me

- wechat: dongyuwei
- gmail: newdongyuwei
