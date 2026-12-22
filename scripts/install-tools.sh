#!/usr/bin/env bash
# Installs Linux builds of the tools pinned in template/rokit.toml, for CI. Locally, use `rokit install`.
set -euo pipefail

hub="$(cd "$(dirname "$0")/.." && pwd)"
bin="${1:?usage: install-tools.sh <bin-dir>}"
mkdir -p "$bin"

version() {
	sed -n "s/^$1 = \".*@\(.*\)\"/\1/p" "$hub/template/rokit.toml"
}

fetch() {
	local tmp
	tmp="$(mktemp -d)"
	curl -sSLf -o "$tmp/tool.zip" "$1"
	unzip -q -o "$tmp/tool.zip" -d "$bin"
	rm -rf "$tmp"
}

stylua="$(version stylua)"
selene="$(version selene)"
rojo="$(version rojo)"
luau_lsp="$(version luau-lsp)"
lune="$(version lune)"

fetch "https://github.com/JohnnyMorganz/StyLua/releases/download/v$stylua/stylua-linux-x86_64.zip"
fetch "https://github.com/Kampfkarren/selene/releases/download/$selene/selene-$selene-linux.zip"
fetch "https://github.com/rojo-rbx/rojo/releases/download/v$rojo/rojo-$rojo-linux-x86_64.zip"
fetch "https://github.com/JohnnyMorganz/luau-lsp/releases/download/$luau_lsp/luau-lsp-linux-x86_64.zip"
fetch "https://github.com/lune-org/lune/releases/download/v$lune/lune-$lune-linux-x86_64.zip"
chmod +x "$bin/stylua" "$bin/selene" "$bin/rojo" "$bin/luau-lsp" "$bin/lune"
echo "installed stylua $stylua, selene $selene, rojo $rojo, luau-lsp $luau_lsp, lune $lune into $bin"
