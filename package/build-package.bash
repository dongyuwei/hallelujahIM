#!/bin/bash
# Builds a per-user .pkg installing into ~/Library/Input Methods (currentUserHome domain).
# No root/sudo needed to build or install.
# Optional: PKG_POSTINSTALL_ACTION=none|logout, APP_PATH=/path/to/hallelujah.app (skip build)
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
    echo "build-package.bash builds a per-user package and does not need sudo. Run without sudo." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

VERSION="${VERSION:-$(date "+%Y%m%d%H%M%S")}"
GIT_HASH=$(git -C "${PROJECT_ROOT}" rev-parse --short HEAD)
if [ -n "$(git -C "${PROJECT_ROOT}" status --porcelain -- src package Info.plist project.pbxproj hallelujah.xcodeproj 2>/dev/null)" ]; then
    GIT_HASH="${GIT_HASH}-dirty"
fi

APP_SOURCE="${APP_PATH:-/tmp/hallelujah/build/release/hallelujah.app}"
if [ -z "${APP_PATH:-}" ]; then
    bash "${PROJECT_ROOT}/build.sh"
fi
if [ ! -d "${APP_SOURCE}" ]; then
    echo "ERROR: App bundle not found at ${APP_SOURCE}" >&2
    exit 1
fi

POSTINSTALL_ACTION="${PKG_POSTINSTALL_ACTION:-none}"
case "${POSTINSTALL_ACTION}" in
    none) ON_CONCLUSION="none" ;;
    logout) ON_CONCLUSION="RequireLogout" ;;
    restart) ON_CONCLUSION="RequireRestart" ;;
    shutdown) ON_CONCLUSION="RequireShutdown" ;;
    *)
        echo "ERROR: Invalid PKG_POSTINSTALL_ACTION '${POSTINSTALL_ACTION}' (expected none, logout, restart or shutdown)" >&2
        exit 1
        ;;
esac

for script_file in "${PROJECT_ROOT}/package/scripts"/*; do
    name=$(basename "${script_file}")
    if [ "${name}" != "preinstall" ] && [ "${name}" != "postinstall" ]; then
        echo "ERROR: Unexpected file in package/scripts: ${name}" >&2
        exit 1
    fi
done

STAGE_DIR=$(mktemp -d "${TMPDIR:-/tmp}/him-pkg.XXXXXX")
cleanup_stage() {
    rm -rf "${STAGE_DIR}"
}
trap cleanup_stage EXIT INT TERM

COMPONENT_NAME="Hallelujah-component.pkg"
pkgbuild \
    --component "${APP_SOURCE}" \
    --identifier "github.dongyuwei.inputmethod.hallelujahInputMethod" \
    --version "${VERSION}" \
    --install-location "Library/Input Methods" \
    --scripts "${PROJECT_ROOT}/package/scripts" \
    "${STAGE_DIR}/${COMPONENT_NAME}"

sed -e "s/__ON_CONCLUSION__/${ON_CONCLUSION}/g" \
    -e "s/__COMPONENT_PKG__/${COMPONENT_NAME}/g" \
    "${PROJECT_ROOT}/package/Distribution" > "${STAGE_DIR}/Distribution.xml"

OUTPUT_PKG="${OUTPUT_PKG:-/tmp/hallelujah-${VERSION}-${GIT_HASH}.pkg}"
rm -f "${OUTPUT_PKG}"

productbuild \
    --distribution "${STAGE_DIR}/Distribution.xml" \
    --package-path "${STAGE_DIR}" \
    "${OUTPUT_PKG}"

echo "Built per-user package (installs into ~/Library/Input Methods): ${OUTPUT_PKG}"
