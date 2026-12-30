#!/usr/bin/env bash
# Build the standalone mx command. No downloaded packages.
set -euo pipefail
start="$PWD"
cd "$(dirname "$0")"
out="$PWD/build"
mkdir -p "$out"
flags=(-swift-version 5)
if [[ $(uname -s) == Linux ]]; then flags+=(-I support/linux); fi
case "${1:-}" in
  test) flags+=(-Onone); out="$out/test"; mkdir -p "$out" ;;
  ""|install) flags+=(-O) ;;
  *) echo "Use ./build.sh, ./build.sh test or ./build.sh install" >&2; exit 2 ;;
esac
swiftc "${flags[@]}" src/*.swift support/OrderedJSON.swift -o "$out/mx"
if [[ ${1:-} == test ]]; then
  for test in tests/test-*.sh; do bash "$test" "$out/mx"; done
elif [[ ${1:-} == install ]]; then
  dest="${PREFIX:-$HOME/.local}/bin"
  if [[ "$dest" != /* ]]; then dest="$start/$dest"; fi
  if [[ -e "$dest/mx" || -L "$dest/mx" ]]; then
    echo "$dest/mx already exists. Your new binary is $out/mx." >&2
    exit 1
  fi
  mkdir -p "$dest"
  install -m 755 "$out/mx" "$dest/mx"
  echo "Installed $dest/mx. Add $dest to PATH if needed."
else
  echo "$out/mx"
fi
