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
- `bash build.sh` — clean Release build; app copied to `/tmp/hallelujah/build/release/hallelujah.app`.
- `sh unit-tests.sh` — XCTest suite (headless, must not touch real user Rime/dictionary data).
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

## User notifications and manual testing

- If a step needs user confirmation or manual GUI action, call `say 'please confirm'`.
- When all tasks of the session are finished, call `say 'task finished'`.
- Remind the user to test manual input in a newly launched TextEdit.app window (existing host apps may hold a stale input method connection and not activate the new IME).
