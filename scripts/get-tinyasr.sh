#!/bin/bash
# Build the pinned tinyasr C library (universal arm64 + x86_64 staticlib) into tinyasr/dist.
# Runs once per (pinned commit, script version, rustc version, Cargo.lock hash): later calls exit in milliseconds.
# Source is always extracted with `git archive <pinned-commit>` so uncommitted local edits never leak in.
# Env:
#   TINYASR_SRC_DIR        git repo/checkout directory to read the pinned commit object from (optional)
#   FORCE_TINYASR_REBUILD  set to 1 to force a clean rebuild (optional)
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT_DIR="$(pwd)"

TINYASR_COMMIT="39021c5372df3d311c9968583c60331e03ab097b"
DIST_DIR="tinyasr/dist"
LIB_FILE="${DIST_DIR}/lib/libtinyasr.a"
HDR_FILE="${DIST_DIR}/include/tinyasr.h"
LID_HDR_FILE="${DIST_DIR}/include/tinylid.h"
STAMP_FILE="${DIST_DIR}/.build-stamp"

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1 || ! command -v rustc >/dev/null 2>&1; then
    echo "ERROR: cargo/rustc not found. Install Rust via rustup (https://rustup.rs)." >&2
    exit 1
fi

LOCK_FILE="${ROOT_DIR}/scripts/tinyasr-Cargo.lock"
LOCK_SHA="$(shasum -a 256 "${LOCK_FILE}" | awk '{print $1}')"
SCRIPT_SHA="$(shasum -a 256 "$0" | awk '{print $1}')"
RUSTC_VERSION="$(rustc --version)"
STAMP_VALUE="${TINYASR_COMMIT}:${SCRIPT_SHA}:${RUSTC_VERSION}:${LOCK_SHA}"

if [ "${FORCE_TINYASR_REBUILD:-0}" != "1" ] \
    && [ -f "${LIB_FILE}" ] && [ -f "${HDR_FILE}" ] && [ -f "${LID_HDR_FILE}" ] && [ -f "${STAMP_FILE}" ] \
    && [ "$(cat "${STAMP_FILE}")" = "${STAMP_VALUE}" ] \
    && xcrun lipo "${LIB_FILE}" -verify_arch arm64 x86_64 2>/dev/null; then
    echo "tinyasr already built (pinned ${TINYASR_COMMIT}), skip Rust build"
    exit 0
fi

if command -v rustup >/dev/null 2>&1; then
    rustup target add aarch64-apple-darwin x86_64-apple-darwin
fi

SRC_COPY="${ROOT_DIR}/tinyasr/src-copy"
WORK_DIR="${ROOT_DIR}/tinyasr/work"

REPO_DIR=""
for candidate in "${TINYASR_SRC_DIR:-}" "${ROOT_DIR}/../tinyasr"; do
    if [ -n "${candidate}" ] && [ -d "${candidate}" ] \
        && git -C "${candidate}" cat-file -e "${TINYASR_COMMIT}^{commit}" 2>/dev/null; then
        REPO_DIR="${candidate}"
        break
    fi
done

if [ -z "${REPO_DIR}" ]; then
    if [ ! -d "${WORK_DIR}/.git" ]; then
        rm -rf "${WORK_DIR}"
        git clone --no-checkout --filter=blob:none https://github.com/dkaraush/tinyasr.git "${WORK_DIR}"
    fi
    if ! git -C "${WORK_DIR}" cat-file -e "${TINYASR_COMMIT}^{commit}" 2>/dev/null; then
        git -C "${WORK_DIR}" fetch --depth 1 origin "${TINYASR_COMMIT}"
    fi
    REPO_DIR="${WORK_DIR}"
fi

# Export exact committed tree (ignores any uncommitted changes in local checkouts).
rm -rf "${SRC_COPY}"
mkdir -p "${SRC_COPY}"
git -C "${REPO_DIR}" archive "${TINYASR_COMMIT}" src include Cargo.toml | tar -x -C "${SRC_COPY}"
cp "${LOCK_FILE}" "${SRC_COPY}/Cargo.lock"

export CARGO_TARGET_DIR="${ROOT_DIR}/tinyasr/cargo-target"
# Strip local checkout path differences from compiler debug/remap metadata for reproducibility.
export RUSTFLAGS="${RUSTFLAGS:-} --remap-path-prefix=${SRC_COPY}=tinyasr-src"
cargo build --locked --manifest-path "${SRC_COPY}/Cargo.toml" --release --features c-api --target aarch64-apple-darwin
cargo build --locked --manifest-path "${SRC_COPY}/Cargo.toml" --release --features c-api --target x86_64-apple-darwin

mkdir -p "${DIST_DIR}/lib" "${DIST_DIR}/include"
xcrun lipo -create \
    "${CARGO_TARGET_DIR}/aarch64-apple-darwin/release/libtinyasr.a" \
    "${CARGO_TARGET_DIR}/x86_64-apple-darwin/release/libtinyasr.a" \
    -output "${LIB_FILE}.tmp"
mv "${LIB_FILE}.tmp" "${LIB_FILE}"
cp "${SRC_COPY}/include/tinyasr.h" "${HDR_FILE}"
cp "${SRC_COPY}/include/tinylid.h" "${LID_HDR_FILE}"
echo "${STAMP_VALUE}" > "${STAMP_FILE}"
echo "tinyasr static library built and cached at ${LIB_FILE}"
