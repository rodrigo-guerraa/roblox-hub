#!/usr/bin/env bash
# Every check CI runs, for running locally before a commit. Needs stylua, selene, rojo, luau-lsp and lune on PATH
# (`rokit install`) and curl.
set -euo pipefail

cd "$(dirname "$0")/.."

for tool in stylua selene rojo luau-lsp lune; do
	command -v "$tool" >/dev/null || {
		echo "check failed: $tool is not on PATH (rokit install)" >&2
		exit 1
	}
done

dirs=()
for d in src tests tools; do
	[ -d "$d" ] && dirs+=("$d")
done

echo "== format"
stylua --check "${dirs[@]}"

echo "== lint"
selene "${dirs[@]}"

echo "== build"
# TestEZ is only needed in Studio; an empty DevPackages folder is enough to build
mkdir -p DevPackages
rojo build -o build.rbxl
rm -f build.rbxl

echo "== types"
# CI doesn't run `wally install`, so TestEZ is missing there and TestRunner's require can't resolve
bash scripts/typecheck.sh --ignore "**/TestRunner.server.lua"

echo "== specs"
# the pure modules, outside Studio; the full run is DevCommand "RunSpecs" in Play
lune run scripts/specs.luau

echo "all checks passed"
