#!/bin/sh
set -eu

# pinyin mode needs librime; fetch the pinned prebuild if it is not there yet
sh scripts/get-librime.sh
sh scripts/get-tinyasr.sh
bash scripts/fetch-asr-models.sh zh lid

xcodebuild test CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO -workspace hallelujah.xcworkspace/ -scheme Tests
