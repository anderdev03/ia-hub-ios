#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="${TOKENS_SRC:-}"
if [ -z "$src" ]; then
    for candidate in "$root/../finance-app-main" "$HOME/dev-side-projects/finance-app-main"; do
        if [ -d "$candidate/design/build/ios" ]; then
            src="$candidate/design/build/ios"
            break
        fi
    done
fi
dst="$root/Sources/HubDesign"

if [ -z "$src" ] || [ ! -f "$src/Tokens.swift" ] || [ ! -f "$src/TokensSupport.swift" ]; then
    echo "No encuentro Tokens.swift y TokensSupport.swift en $src" >&2
    echo "Ejecuta 'pnpm tokens' en finance-app o pasa TOKENS_SRC=<ruta>" >&2
    exit 1
fi

mkdir -p "$dst"
cp "$src/Tokens.swift" "$src/TokensSupport.swift" "$dst/"
echo "Tokens copiados desde $src"
