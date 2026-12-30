#!/usr/bin/env bash
# Run natively or in the matching Linux container. Include the Swift runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
case $(uname -m) in
  x86_64) arch=x86_64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) echo 'Unsupported Linux architecture' >&2; exit 1 ;;
esac
# Ubuntu 22.04 backported SQLite's WAL-reset fix in 3.37.2-2ubuntu0.11 (LP #2171337).
# Only opt in for that package series. Other builds check the version at runtime.
flags=()
if command -v dpkg-query >/dev/null; then
  version=$(dpkg-query -W -f='${Version}' libsqlite3-dev)
  if [[ $version == 3.37.2-2ubuntu0.* ]] && dpkg --compare-versions "$version" ge 3.37.2-2ubuntu0.11; then
    flags+=(-D MX_SQLITE_WAL_BACKPORT)
  fi
fi
mkdir -p build/dist build/static
sqlite=$(cc -print-file-name=libsqlite3.a)
[[ -f $sqlite ]] || { echo "Install the static SQLite library" >&2; exit 1; }
ln -sf "$sqlite" build/static/libsqlite3.a
swiftc -O -swift-version 5 -static-stdlib -I support/linux -L "$PWD/build/static" "${flags[@]}" \
  src/*.swift support/OrderedJSON.swift -o build/mx
strip --strip-unneeded build/mx
build/mx --version
deps=$(ldd build/mx)
echo "$deps"
if grep -Eq 'libswift|libsqlite|not found' <<< "$deps"; then
  echo "Expected a self-contained Swift and SQLite build" >&2
  exit 1
fi
gzip -n -9 -c build/mx > "build/dist/mx-linux-$arch.gz"
