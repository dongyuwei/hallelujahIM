#!/bin/sh
set -eu

if ! command -v clang-format >/dev/null 2>&1; then
  echo 'Error: clang-format is not installed. Run: brew install clang-format' >&2
  exit 1
fi

find src Tests -type f \( -name '*.h' -o -name '*.m' -o -name '*.mm' \) -print0 | xargs -0 clang-format -i
