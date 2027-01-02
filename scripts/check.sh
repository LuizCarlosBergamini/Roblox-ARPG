#!/usr/bin/env bash
# Mesmas checagens da CI (.github/workflows/ci.yml), para rodar antes de commitar:
#   bash scripts/check.sh        # tudo
#   bash scripts/check.sh lint   # só formato, lint e tipos (job "lint" da CI)
#   bash scripts/check.sh test   # só os testes de regra (job "test" da CI)
# Formato (StyLua), lint (selene), tipos (luau-lsp) e testes de regra (Lune, scripts/run-tests.luau).
# Os specs também rodam no Studio (Play); tests/studio só lá.
set -euo pipefail
cd "$(dirname "$0")/.."

check_lint() {
	DEFS=".luau-lsp/globalTypes.d.luau"
	if [ ! -f "$DEFS" ]; then
		mkdir -p .luau-lsp
		curl -sSfL -o "$DEFS" https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau
	fi
	[ -f roblox.yml ] || selene generate-roblox-std

	echo "== StyLua"
	stylua --check src tests scripts
	echo "== selene"
	selene src tests scripts
	echo "== luau-lsp"
	rojo sourcemap default.project.json -o sourcemap.json --include-non-scripts
	luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json --definitions="$DEFS" \
		--ignore="roblox_packages/**" --ignore="roblox_server_packages/**" src tests
}

check_test() {
	echo "== testes"
	mkdir -p .luau-lsp
	PLACE=".luau-lsp/tests.rbxl" # pasta ignorada pelo git
	rojo build default.project.json -o "$PLACE"
	lune run scripts/run-tests "$PLACE"
}

case "${1:-all}" in
lint) check_lint ;;
test) check_test ;;
all)
	check_lint
	check_test
	;;
*)
	echo "uso: bash scripts/check.sh [lint|test]" >&2
	exit 2
	;;
esac
echo "OK"
