#!/usr/bin/env bash
# Fetch and unpack tinyasr models (uncompressed .tzf and silero_vad.onnx) for bundling.
# Usage: bash scripts/fetch-asr-models.sh [zh|en|lid|all]
# Env:
#   TINYASR_MODEL_DIR   local directory containing .tzf.gz / .onnx.gz files (skips network if present)
#   ASR_MODEL_SOURCE    "github" (default, GitHub raw first) or "mirror" (hf-mirror.com first)
set -euo pipefail

cd "$(dirname "$0")/.."

TINYASR_COMMIT="39021c5372df3d311c9968583c60331e03ab097b"
HF_REVISION="7a22af6ecb5b28aab96afb92be6b528b079a4d7d"

GH_RAW_BASE="https://raw.githubusercontent.com/dkaraush/tinyasr/${TINYASR_COMMIT}/models"
HF_MIRROR_BASE="https://hf-mirror.com/TelegramMessenger/TinyASR/resolve/${HF_REVISION}/models"

CACHE_DIR="tinyasr/model-cache"
OUT_DIR="${ASR_MODEL_OUT_DIR:-tinyasr/models-unpacked}"
mkdir -p "${CACHE_DIR}" "${OUT_DIR}"

RAW_SHA_ZH="77e634e6b16298862169df056b9f279dc9d4fd13f982eccc4f690c86a35e1bdd"
RAW_SHA_EN="93d31b5893148bc52012611ad0075fd84d1b51eee5b32bac8fca39fa1c8afdf3"
RAW_SHA_VAD="f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31"
RAW_SHA_LID="fd4535843d26625a3267b5ca269e145007c62188da718672930bb409653e64bc"

gunzip_matches_sha() {
    local gz="$1" expected="$2" actual
    actual="$(gzip -dc "${gz}" 2>/dev/null | shasum -a 256 | awk '{print $1}')" || return 1
    [ "${actual}" = "${expected}" ]
}

prepare_model() {
    local gz_name="$1" out_name="$2" raw_sha="$3"
    local cached_gz="${CACHE_DIR}/${gz_name}"
    local out_path="${OUT_DIR}/${out_name}"

    if [ -f "${out_path}" ]; then
        local out_sha
        out_sha="$(shasum -a 256 "${out_path}" | awk '{print $1}')"
        if [ "${out_sha}" = "${raw_sha}" ]; then
            echo "${out_name} already unpacked and verified"
            return 0
        fi
    fi

    local local_gz=""
    if [ -n "${TINYASR_MODEL_DIR:-}" ] && [ -f "${TINYASR_MODEL_DIR}/${gz_name}" ]; then
        local_gz="${TINYASR_MODEL_DIR}/${gz_name}"
    elif [ -f "../tinyasr/models/${gz_name}" ]; then
        local_gz="../tinyasr/models/${gz_name}"
    fi
    if [ -n "${local_gz}" ]; then
        if gunzip_matches_sha "${local_gz}" "${raw_sha}"; then
            cp "${local_gz}" "${cached_gz}"
            gzip -dc "${cached_gz}" > "${out_path}"
            echo "Unpacked ${out_name} from local ${local_gz}"
            return 0
        fi
        echo "WARNING: local ${local_gz} failed checksum; trying network" >&2
    fi

    if [ -f "${cached_gz}" ] && gunzip_matches_sha "${cached_gz}" "${raw_sha}"; then
        gzip -dc "${cached_gz}" > "${out_path}"
        echo "Unpacked ${out_name} from cache"
        return 0
    fi
    rm -f "${cached_gz}"

    local urls=("${GH_RAW_BASE}/${gz_name}" "${HF_MIRROR_BASE}/${gz_name}")
    if [ "${ASR_MODEL_SOURCE:-github}" = "mirror" ]; then
        urls=("${HF_MIRROR_BASE}/${gz_name}" "${GH_RAW_BASE}/${gz_name}")
    fi

    for url in "${urls[@]}"; do
        echo "Downloading ${url}"
        if curl --fail --location --silent --show-error --retry 3 --retry-delay 2 \
            -o "${cached_gz}.part" "${url}"; then
            mv "${cached_gz}.part" "${cached_gz}"
            if gunzip_matches_sha "${cached_gz}" "${raw_sha}"; then
                gzip -dc "${cached_gz}" > "${out_path}"
                echo "Unpacked and verified ${out_name}"
                return 0
            fi
            echo "Checksum mismatch after decompressing from ${url}" >&2
        fi
        rm -f "${cached_gz}" "${cached_gz}.part"
    done

    echo "ERROR: Failed to fetch verified ${gz_name}" >&2
    exit 1
}

run_one() {
    case "$1" in
        zh)
            prepare_model "zh.tzf.gz" "zh.tzf" "${RAW_SHA_ZH}"
            prepare_model "silero_vad.onnx.gz" "silero_vad.onnx" "${RAW_SHA_VAD}"
            ;;
        en)
            prepare_model "en-es-it-pt.tzf.gz" "en-es-it-pt.tzf" "${RAW_SHA_EN}"
            prepare_model "silero_vad.onnx.gz" "silero_vad.onnx" "${RAW_SHA_VAD}"
            ;;
        lid)
            prepare_model "tinylid.bin.gz" "tinylid.bin" "${RAW_SHA_LID}"
            prepare_model "silero_vad.onnx.gz" "silero_vad.onnx" "${RAW_SHA_VAD}"
            ;;
        all)
            prepare_model "zh.tzf.gz" "zh.tzf" "${RAW_SHA_ZH}"
            prepare_model "en-es-it-pt.tzf.gz" "en-es-it-pt.tzf" "${RAW_SHA_EN}"
            prepare_model "silero_vad.onnx.gz" "silero_vad.onnx" "${RAW_SHA_VAD}"
            ;;
        *)
            echo "Usage: $0 [zh|en|lid|all]..." >&2
            exit 2
            ;;
    esac
}

if [ "$#" -eq 0 ]; then
    run_one "all"
else
    for mode in "$@"; do
        run_one "${mode}"
    done
fi
