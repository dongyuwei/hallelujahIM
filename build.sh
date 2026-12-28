#!/bin/bash
set -euo pipefail

# pinyin mode needs librime; fetch the pinned prebuild if it is not there yet
sh scripts/get-librime.sh
sh scripts/get-tinyasr.sh

xcodebuild -version
clang -v
DERIVED_DATA_DIR=/tmp/hallelujah/derived-data
RELEASE_OUTPUT_DIR=/tmp/hallelujah/build/release
rm -rf /tmp/hallelujah

# Use a dedicated DerivedData instead of overriding CONFIGURATION_BUILD_DIR so
# Pods' per-target subdirectories match FRAMEWORK_SEARCH_PATHS, then copy the
# app to the path expected by package/build-package.bash.
xcodebuild clean -workspace hallelujah.xcworkspace/ -scheme hallelujah -derivedDataPath "${DERIVED_DATA_DIR}"

xcodebuild -workspace hallelujah.xcworkspace/ -scheme hallelujah -derivedDataPath "${DERIVED_DATA_DIR}" -configuration "Release" BUILD_LIBRARY_FOR_DISTRIBUTION=YES

mkdir -p "${RELEASE_OUTPUT_DIR}"
cp -R "${DERIVED_DATA_DIR}/Build/Products/Release/hallelujah.app" "${RELEASE_OUTPUT_DIR}/"
