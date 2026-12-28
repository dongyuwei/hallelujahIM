#!/usr/bin/env bash
# Produce four app variants from one compiled base app and package each into .pkg and .app.zip:
#   default : no bundled voice model (models downloaded on demand at runtime)
#   zh      : bundles zh.tzf + silero_vad.onnx
#   en      : bundles en-es-it-pt.tzf + silero_vad.onnx (voice uses the "en" language only)
#   both    : bundles both zh.tzf and en-es-it-pt.tzf (+ silero_vad.onnx), zero download for zh/en
# Env:
#   APP_PATH             base hallelujah.app path (default /tmp/hallelujah/build/release/hallelujah.app)
#   VARIANT_OUT_DIR      output dir (default /tmp/hallelujah-variants)
#   PKG_POSTINSTALL_ACTION  default "logout"
set -euo pipefail

cd "$(dirname "$0")/.."

BASE_APP="${APP_PATH:-/tmp/hallelujah/build/release/hallelujah.app}"
if [ ! -d "${BASE_APP}" ]; then
    echo "Base app missing at ${BASE_APP}, running build.sh first..."
    bash build.sh
fi

bash scripts/fetch-asr-models.sh all

OUT_DIR="${VARIANT_OUT_DIR:-/tmp/hallelujah-variants}"
rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}"

SHA="$(git rev-parse --short HEAD)"
VERSION="$(date "+%Y%m%d%H%M%S")"
POSTINSTALL_ACTION="${PKG_POSTINSTALL_ACTION:-logout}"
MODEL_SRC_DIR="tinyasr/models-unpacked"

make_variant() {
    local variant="$1"
    local stage="${OUT_DIR}/stage-${variant}"
    local app="${stage}/hallelujah.app"
    mkdir -p "${stage}"
    ditto "${BASE_APP}" "${app}"

    rm -rf "${app}/Contents/Resources/asr"
    if [ "${variant}" = "zh" ]; then
        mkdir -p "${app}/Contents/Resources/asr"
        cp "${MODEL_SRC_DIR}/zh.tzf" "${MODEL_SRC_DIR}/silero_vad.onnx" "${app}/Contents/Resources/asr/"
    elif [ "${variant}" = "en" ]; then
        mkdir -p "${app}/Contents/Resources/asr"
        cp "${MODEL_SRC_DIR}/en-es-it-pt.tzf" "${MODEL_SRC_DIR}/silero_vad.onnx" "${app}/Contents/Resources/asr/"
    elif [ "${variant}" = "both" ]; then
        mkdir -p "${app}/Contents/Resources/asr"
        cp "${MODEL_SRC_DIR}/zh.tzf" "${MODEL_SRC_DIR}/en-es-it-pt.tzf" "${MODEL_SRC_DIR}/silero_vad.onnx" \
            "${app}/Contents/Resources/asr/"
    fi

    codesign --force --deep --sign - "${app}"
    codesign --verify --deep --strict "${app}"

    local pkg_path="${OUT_DIR}/hallelujah-${variant}-${VERSION}-${SHA}.pkg"
    local zip_path="${OUT_DIR}/hallelujah-${variant}-${VERSION}-${SHA}.app.zip"
    APP_PATH="${app}" VERSION="${VERSION}" OUTPUT_PKG="${pkg_path}" PKG_POSTINSTALL_ACTION="${POSTINSTALL_ACTION}" \
        bash package/build-package.bash
    ditto -c -k --sequesterRsrc --keepParent "${app}" "${zip_path}"

    rm -rf "${stage}"
    echo "Variant ${variant} ready:"
    echo "  pkg: ${pkg_path}"
    echo "  zip: ${zip_path}"
}

make_variant "default"
make_variant "zh"
make_variant "en"
make_variant "both"
