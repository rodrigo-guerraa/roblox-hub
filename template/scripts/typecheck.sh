#!/usr/bin/env bash
# Type check with luau-lsp and the Roblox API types. `luau-lsp analyze` does not download those types itself:
# without them every Roblox global (Instance, workspace, game) is an "Unknown global" and no real error shows.
# The types are downloaded once into .luau-lsp/ (gitignored); pass --refresh first to fetch the latest.
# Other arguments go to luau-lsp, e.g. --ignore "**/SomeFile.lua". Needs rojo, luau-lsp and curl.
set -euo pipefail

cd "$(dirname "$0")/.."

if [ "${1:-}" = "--refresh" ]; then
	rm -f .luau-lsp/globalTypes.None.d.luau
	shift
fi
if [ ! -s .luau-lsp/globalTypes.None.d.luau ]; then
	mkdir -p .luau-lsp
	# None = the security level of a game's own scripts, from luau-lsp's CDN mirror of its scripts/ folder
	curl -sSfL -o .luau-lsp/globalTypes.None.d.luau https://luau-lsp.pages.dev/type-definitions/globalTypes.None.d.luau
fi

dirs=() # not tests/: specs use TestEZ's globals (describe, it, expect), which luau-lsp doesn't know
for d in src tools; do
	[ -d "$d" ] && dirs+=("$d")
done

mkdir -p DevPackages # before `wally install`, so the project still maps
rojo sourcemap default.project.json -o sourcemap.json >/dev/null
# ProfileStore is third-party code, kept exactly as published
luau-lsp analyze --platform=roblox --definitions=@roblox=.luau-lsp/globalTypes.None.d.luau --sourcemap=sourcemap.json \
	--ignore "**/ProfileStore.lua" "$@" "${dirs[@]}"
