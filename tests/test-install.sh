#!/usr/bin/env bash
# ./build.sh install, then the installed mx, all inside a throwaway folder.
# A stand-in swiftc hands build.sh the mx that is already built, so nothing is compiled again.
#     bash tests/test-install.sh /absolute/path/to/mx
set -euo pipefail
built=${1:?usage: test-install.sh /absolute/path/to/mx}
[[ $built == /* && -x $built ]] || { echo "not an executable, absolute path: $built" >&2; exit 2; }
project=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
box=$(mktemp -d)
trap 'rm -rf "$box"' EXIT
box=$(cd "$box" && pwd -P)

# macOS finds the home folder without HOME, so the state folder is named as well.
export HOME="$box/home" CFFIXED_USER_HOME="$box/home" MX_COORD_HOME="$box/state"
export CLAUDE_CONFIG_DIR="$box/claude" CODEX_HOME="$box/codex"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset PREFIX CODEX_THREAD_ID CLAUDE_CODE_SESSION_ID MX_AGENT_ID
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE

fail() { echo "FAIL install: $1" >&2; exit 1; }
has() { [[ $2 == *"$3"* ]] || fail "$1 (wanted: $3, got: $2)"; }

# build.sh works in its own folder, so a copy keeps the real build/ as it is.
copy="$box/project copy"
mkdir -p "$copy" "$box/tools" "$HOME"
cp -R "$project/build.sh" "$project/src" "$project/support" "$copy/"
cat >"$box/tools/swiftc" <<'END'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$@" >"$SWIFTC_LOG"
while [[ $1 != -o ]]; do shift; done
cp "$BUILT_MX" "$2"
END
chmod +x "$box/tools/swiftc"
export SWIFTC_LOG="$box/swiftc.log" BUILT_MX="$built"
install_to() { PATH="$box/tools:$PATH" PREFIX="$1" bash "$copy/build.sh" install 2>&1; }

# A new install, under a path with spaces
prefix="$box/my tools"
out=$(install_to "$prefix") || fail "new install: $out"
has "says where it went" "$out" "Installed $prefix/bin/mx."
cmp -s "$built" "$prefix/bin/mx" || fail "installed file differs from the build"
[[ -x $prefix/bin/mx ]] || fail "installed file isn't executable"
grep -qx -- -O "$SWIFTC_LOG" || fail "install isn't an optimized build"
for source in "$project"/src/*.swift; do
    grep -qxF "src/${source##*/}" "$SWIFTC_LOG" || fail "${source##*/} isn't compiled"
done

# A relative prefix starts where the caller ran the installer
(cd "$box" && install_to "relative dir") >/dev/null || fail "relative prefix"
[[ -x "$box/relative dir/bin/mx" ]] || fail "relative prefix resolved against the build directory"

# Without PREFIX it goes to ~/.local, here a made-up home
out=$(PATH="$box/tools:$PATH" bash "$copy/build.sh" install 2>&1) || fail "default install: $out"
[[ -x $HOME/.local/bin/mx ]] || fail "default install missed ~/.local/bin"

# Whatever is already there stays, a link to nowhere included
mkdir -p "$box/taken/bin" "$box/linked/bin"
echo "someone else's mx" >"$box/taken/bin/mx"
if out=$(install_to "$box/taken"); then fail "replaced an existing mx"; fi
has "existing mx explained" "$out" "$box/taken/bin/mx already exists"
[[ $(cat "$box/taken/bin/mx") == "someone else's mx" ]] || fail "existing mx was changed"
ln -s "$box/nowhere" "$box/linked/bin/mx"
if out=$(install_to "$box/linked"); then fail "installed over a dangling link"; fi
has "dangling link explained" "$out" "$box/linked/bin/mx already exists"
[[ -L $box/linked/bin/mx && $(readlink "$box/linked/bin/mx") == "$box/nowhere" && ! -e $box/nowhere ]] ||
    fail "dangling link was changed or followed"

# The installed command, found on PATH, with two made-up sessions in a made-up repository
PATH="$prefix/bin:$PATH"
hash -r
[[ $(command -v mx) == "$prefix/bin/mx" ]] || fail "another mx is first on PATH"
version=$(mx --version)
[[ $version =~ ^mx\ [0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version: $version"
git init -q "$box/sample repo"
cd "$box/sample repo"
has "empty board" "$(mx who)" "No active sessions here."
has "claim" "$(mx claim --id boat-agent src/Boat.swift)" "Claimed src/Boat.swift."
has "overlap" "$(mx claim --id oar-agent src)" "Also being changed by:"
has "conflict" "$(mx conflicts --json)" '{"conflicts":[{"members":["boat-agent","oar-agent"],"path":"src/Boat.swift"}]}'
mx ask --id oar-agent boat-agent "Done soon?" >/dev/null
has "message" "$(mx inbox --id boat-agent)" '"Done soon?"'
mx done --id oar-agent >/dev/null
has "released" "$(mx conflicts)" "No file is being changed twice."
[[ -f $MX_COORD_HOME/coordination.sqlite ]] || fail "state isn't in the throwaway folder"

echo "PASS install, refusals, version and installed CLI"
