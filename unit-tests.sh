#!/bin/sh
set -eu

# pinyin mode needs librime; fetch the pinned prebuild if it is not there yet
sh scripts/get-librime.sh

xcodebuild test CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO -workspace hallelujah.xcworkspace/ -scheme Tests
