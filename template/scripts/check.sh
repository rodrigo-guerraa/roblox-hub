#!/usr/bin/env bash
# Every check CI runs, for running locally before a commit. Needs stylua, selene and rojo on PATH (`rokit install`).
set -euo pipefail

cd "$(dirname "$0")/.."

for tool in stylua selene rojo; do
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

echo "all checks passed"
