#!/bin/sh
# Local development install into ~/Library/Input Methods — no sudo required.
# Usage: sh dev.sh
set -eu

if [ "$(id -u)" -eq 0 ]; then
    echo "dev.sh installs into ~/Library/Input Methods and does not need sudo. Run: sh dev.sh" >&2
    exit 1
fi

SCRIPT_DIR=$(CDPATH= cd "$(dirname "$0")" && pwd)
cd "${SCRIPT_DIR}"

USER_HOME="${HOME}"
TARGET_DIR="${USER_HOME}/Library/Input Methods"
TARGET_APP="${TARGET_DIR}/hallelujah.app"
APP_BIN="${TARGET_APP}/Contents/MacOS/hallelujah"

sh scripts/get-librime.sh
sh scripts/get-tinyasr.sh

DERIVED_DATA="${TMPDIR:-/tmp}hallelujah-dev-derived"
mkdir -p "${DERIVED_DATA}"
xcodebuild -workspace hallelujah.xcworkspace -scheme hallelujah -configuration Release -derivedDataPath "${DERIVED_DATA}" build

BUILT_APP="${DERIVED_DATA}/Build/Products/Release/hallelujah.app"
if [ ! -d "${BUILT_APP}" ]; then
    echo "ERROR: Build output app not found at ${BUILT_APP}" >&2
    exit 1
fi

mkdir -p "${TARGET_DIR}"
STAGE_DIR="${TARGET_DIR}/.hallelujah-stage-$$"
cleanup_stage() {
    rm -rf "${STAGE_DIR}" 2>/dev/null || true
}
trap cleanup_stage EXIT INT TERM

ditto "${BUILT_APP}" "${STAGE_DIR}/hallelujah.app"
if [ -d "${TARGET_APP}" ]; then
    mv "${TARGET_APP}" "${STAGE_DIR}/old-hallelujah.app"
fi
mv "${STAGE_DIR}/hallelujah.app" "${TARGET_APP}"
rm -rf "${STAGE_DIR}/old-hallelujah.app"

pkill -x hallelujah 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -x hallelujah >/dev/null || break
    sleep 0.3
done
pkill -9 -x hallelujah 2>/dev/null || true

LEGACY_SYSTEM_APP="/Library/Input Methods/hallelujah.app"
if [ -d "${LEGACY_SYSTEM_APP}" ]; then
    rm -rf "${LEGACY_SYSTEM_APP}" 2>/dev/null || true
fi

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "${LSREGISTER}" ]; then
    "${LSREGISTER}" -dump 2>/dev/null \
        | sed -E -n 's/^path:[[:space:]]+(.+)[[:space:]]+\(0x[0-9a-f]+\)$/\1/p' \
        | grep '/hallelujah\.app$' \
        | sort -u \
        | while IFS= read -r app_path; do
            if [ "${app_path}" != "${TARGET_APP}" ]; then
                "${LSREGISTER}" -u "${app_path}" 2>/dev/null || true
            fi
        done
    "${LSREGISTER}" -f "${TARGET_APP}" 2>/dev/null || true
fi

if [ -d "${LEGACY_SYSTEM_APP}" ]; then
    echo "WARNING: legacy system-wide bundle still exists at ${LEGACY_SYSTEM_APP} (owned by root)." >&2
    echo "Having both /Library and ~/Library copies causes duplicate menu items; remove the old one with:" >&2
    echo "  sudo rm -rf \"${LEGACY_SYSTEM_APP}\"" >&2
fi

"${APP_BIN}" --install
"${APP_BIN}" --enable || true
"${APP_BIN}" --select || true

if "${APP_BIN}" --verify; then
    echo "hallelujah IME installed to ${TARGET_APP}, enabled and selected. Open a new TextEdit.app window to test."
else
    echo "hallelujah IME installed to ${TARGET_APP}, but macOS did not persist automatic enablement yet."
    echo "This can happen on macOS 26+ or for unnotarized builds: log out and back in (login scan persists registration),"
    echo "or add Hallelujah manually in System Settings -> Keyboard -> Input Sources -> +, then test in a new TextEdit.app."
fi
