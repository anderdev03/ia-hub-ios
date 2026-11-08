#!/usr/bin/env bash
set -euo pipefail

if command -v swift >/dev/null 2>&1; then
  swift --version
  exit 0
fi

ARCH="$(uname -m)"
TMP="$(mktemp -d)"
cd "$TMP"

curl -fsSLO "https://download.swift.org/swiftly/linux/swiftly-${ARCH}.tar.gz"
tar zxf "swiftly-${ARCH}.tar.gz"
./swiftly init --no-modify-profile --assume-yes --quiet-shell-followup

# shellcheck disable=SC1091
. "${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}/env.sh"
hash -r
swiftly install latest
swift --version
