#!/usr/bin/env bash
# Mesmas checagens da CI (.github/workflows/ci.yml), para rodar antes de commitar:
#   bash scripts/check.sh
# Formato (StyLua), lint (selene) e tipos (luau-lsp). Os testes de regra rodam no Studio (Play).
set -euo pipefail
cd "$(dirname "$0")/.."

DEFS=".luau-lsp/globalTypes.d.luau"
if [ ! -f "$DEFS" ]; then
	mkdir -p .luau-lsp
	curl -sSfL -o "$DEFS" https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau
fi
[ -f roblox.yml ] || selene generate-roblox-std

echo "== StyLua"
stylua --check src tests
echo "== selene"
selene src tests
echo "== luau-lsp"
rojo sourcemap default.project.json -o sourcemap.json --include-non-scripts
luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json --definitions="$DEFS" \
	--ignore="roblox_packages/**" --ignore="roblox_server_packages/**" src tests
echo "OK"
