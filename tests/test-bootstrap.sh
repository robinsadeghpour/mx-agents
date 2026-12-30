#!/usr/bin/env bash
# docs/install.sh as `curl ... | bash` runs it, offline and inside a throwaway folder.
# Stand-ins for curl and uname serve made-up releases, and copies of the script get their hashes.
#     bash tests/test-bootstrap.sh /absolute/path/to/mx
set -euo pipefail
built=${1:?usage: test-bootstrap.sh /absolute/path/to/mx}
[[ $built == /* && -x $built ]] || { echo "not an executable, absolute path: $built" >&2; exit 2; }
project=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
box=$(mktemp -d)
trap 'rm -rf "$box"' EXIT
box=$(cd "$box" && pwd -P)
export HOME="$box/home" CFFIXED_USER_HOME="$box/home" MX_COORD_HOME="$box/state"
export ASSETS="$box/assets" CURL_LOG="$box/curl.log" FAKE_OS=Linux FAKE_ARCH=x86_64
unset MX_INSTALL_DIR
mkdir -p "$HOME" "$box/tools"

fail() { echo "FAIL bootstrap: $1" >&2; exit 1; }
has() { [[ $2 == *"$3"* ]] || fail "$1 (wanted: $3, got: $2)"; }
hasnt() { [[ $2 != *"$3"* ]] || fail "$1 (unwanted: $3, got: $2)"; }
sum() { if command -v sha256sum >/dev/null; then sha256sum <"$1"; else shasum -a 256 <"$1"; fi | cut -d ' ' -f 1; }
files() { (cd "$1" && find . ! -name . -prune | sed 's@^./@@') | LC_ALL=C sort | tr '\n' ' '; }

cat >"$box/tools/curl" <<'END'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$CURL_LOG"
[[ " $* " == *" --proto =https --proto-redir =https "* ]] || exit 3
while (($#)); do
    case $1 in
        -o) out=$2; shift ;;
        https://*) url=$1 ;;
    esac
    shift
done
base=https://github.com/robinsadeghpour/mx-agents/releases/download
[[ $url == "$base"/* ]] || exit 6
if [[ -n ${ARRIVES:-} ]]; then echo "someone else's mx" >"$ARRIVES"; fi
cp "$ASSETS/${url#"$base"/}" "$out" 2>/dev/null || exit 22
END
cat >"$box/tools/uname" <<'END'
#!/usr/bin/env bash
case ${1:-} in -s) echo "$FAKE_OS" ;; -m) echo "$FAKE_ARCH" ;; *) exit 1 ;; esac
END
chmod +x "$box/tools/curl" "$box/tools/uname"
clean_path="$box/tools:/usr/bin:/bin:/usr/sbin:/sbin"

# release <version> <program>: its files, and an install-<version>.sh that knows their hashes.
# Each target is compressed differently, so mixing up two hashes shows.
release() {
    local files="$ASSETS/v$1"
    mkdir -p "$files"
    gzip -1 <"$2" >"$files/mx-macos-universal.gz"
    gzip -6 <"$2" >"$files/mx-linux-x86_64.gz"
    gzip -9 <"$2" >"$files/mx-linux-arm64.gz"
    sed -e "s/^version=.*/version=$1/" \
        -e "s/^sha_macos=.*/sha_macos=$(sum "$files/mx-macos-universal.gz")/" \
        -e "s/^sha_linux_x86_64=.*/sha_linux_x86_64=$(sum "$files/mx-linux-x86_64.gz")/" \
        -e "s/^sha_linux_arm64=.*/sha_linux_arm64=$(sum "$files/mx-linux-arm64.gz")/" \
        "$project/docs/install.sh" >"$box/install-$1.sh"
}
# program <file> <what it says>
program() { printf '#!/bin/sh\necho "%s"\n' "$2" >"$1"; chmod +x "$1"; }
# run <script>: the system bash, which is 3.2 on macOS. Output in $out, status returned.
run() { : >"$CURL_LOG"; out=$(cat "$1" | PATH="${path:-$clean_path}" /bin/bash 2>&1); }
into() { MX_INSTALL_DIR="$1" run "$2"; }
no_download() { [[ ! -s $CURL_LOG ]] || fail "$1 downloaded something"; }

now=$("$built" --version)
now=${now#mx }
[[ $now =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version of the build: $now"
program "$box/mx-old" "mx 0.0.9"
program "$box/mx-later" "mx 99.0.0"
program "$box/mx-broken" "library not found"
release "$now" "$built"
release 0.0.9 "$box/mx-old"
release 99.0.0 "$box/mx-later"
release 98.0.0 "$box/mx-broken"
program "$box/mx-exit" "mx 97.0.1"
echo "exit 1" >>"$box/mx-exit"
release 97.0.1 "$box/mx-exit"
current="$box/install-$now.sh" old="$box/install-0.0.9.sh"

# The script itself: pinned hashes, and the call that starts it all on the last line
for name in sha_macos sha_linux_x86_64 sha_linux_arm64; do
    grep -Eqx "$name=[0-9a-f]{64}" "$project/docs/install.sh" || fail "$name isn't a SHA-256"
done
[[ $(tail -n 1 "$project/docs/install.sh") == 'main "$@"' ]] || fail "main isn't the last line"

# A script cut off anywhere before that does nothing
size=$(($(wc -c <"$current") - 11))
for cut in 1 2 3 4 5 6 7 8 9 10 11 12; do
    head -c $((size * cut / 12)) "$current" >"$box/cut.sh"
    run "$box/cut.sh" || true
    no_download "a cut-off script"
    [[ -z $(files "$HOME") ]] || fail "a cut-off script left files"
done

# A new install in the default folder, with a line to paste for PATH
run "$current" || fail "new install: $out"
bin="$HOME/.local/bin"
has "says where it went" "$out" "Installed mx $now at $bin/mx."
has "PATH line" "$out" "export PATH=$bin:\"\$PATH\""
cmp -s "$built" "$bin/mx" || fail "installed file differs from the build"
[[ -x $bin/mx && $(files "$bin") == ".mx-receipt mx " ]] || fail "installed files: $(files "$bin")"
[[ $(files "$HOME") == ".local " ]] || fail "touched the home folder: $(files "$HOME")"
[[ $(cat "$bin/.mx-receipt") == "mx-install-receipt 1
version $now
sha256 $(sum "$built")" ]] || fail "receipt: $(cat "$bin/.mx-receipt")"

# Again: nothing to do, and nothing to say about PATH once it's there
path="$bin:$clean_path" run "$current" || fail "second run: $out"
[[ $out == "mx $now is already installed at $bin/mx." ]] || fail "second run said: $out"
no_download "a second run"

# Every target gets its own file
for target in "Darwin arm64 macos-universal" "Darwin x86_64 macos-universal" "Linux x86_64 linux-x86_64" \
    "Linux aarch64 linux-arm64" "Linux arm64 linux-arm64"; do
    read -r FAKE_OS FAKE_ARCH name <<<"$target"
    into "$box/$FAKE_OS-$FAKE_ARCH" "$current" || fail "$target: $out"
    has "$target" "$(cat "$CURL_LOG")" "/v$now/mx-$name.gz"
done
for target in "Linux riscv64" "Linux i686" "Darwin ppc" "FreeBSD x86_64"; do
    read -r FAKE_OS FAKE_ARCH <<<"$target"
    if into "$box/unsupported" "$current"; then fail "installed on $target"; fi
    has "$target explained" "$out" "no ready-made mx for $FAKE_OS on $FAKE_ARCH"
    no_download "$target"
done
[[ ! -e $box/unsupported ]] || fail "unsupported system left a folder"
FAKE_OS=Linux FAKE_ARCH=x86_64

# An update keeps the hash of the mx it replaced, under a path with spaces
spaced="$box/my \$tools"
into "$spaced" "$old" || fail "old version: $out"
[[ $("$spaced/mx" --version) == "mx 0.0.9" ]] || fail "old version isn't there"
into "$spaced/" "$current" || fail "update: $out"
has "update explained" "$out" "Updated $spaced/mx to mx $now."
cmp -s "$built" "$spaced/mx" || fail "update didn't replace mx"
[[ $(files "$spaced") == ".mx-receipt mx " ]] || fail "update left files: $(files "$spaced")"
has "receipt after update" "$(cat "$spaced/.mx-receipt")" "previous $(sum "$box/mx-old")"
line=$(grep 'export PATH=' <<<"$out")
[[ $(PATH=/usr/bin:/bin; eval "$line"; command -v mx) == "$spaced/mx" ]] || fail "PATH line doesn't work: $line"

# An update that stopped after writing the receipt can be finished
cp "$box/mx-old" "$spaced/mx"
into "$spaced" "$current" || fail "finishing an update: $out"
cmp -s "$built" "$spaced/mx" || fail "update wasn't finished"

# An older script doesn't take a newer mx back
into "$box/later" "$box/install-99.0.0.sh" || fail "later version: $out"
into "$box/later" "$current" || fail "older script: $out"
has "newer mx explained" "$out" "newer than this script's $now"
cmp -s "$box/mx-later" "$box/later/mx" || fail "newer mx was replaced"

# Another mx earlier on PATH is pointed out
mkdir "$box/first"
program "$box/first/mx" "another mx"
path="$box/first:$bin:$clean_path" run "$current" || fail "shadowed run: $out"
has "earlier mx" "$out" "Your shell finds $box/first/mx first."

# Bad downloads leave an installed mx as it was, and never create a new one
into "$box/kept" "$old" || fail "old version: $out"
before=$(cat "$box/kept/.mx-receipt")
sed 's/^\(sha_[a-z0-9_]*\)=.*/\1=0000000000000000000000000000000000000000000000000000000000000000/' \
    "$current" >"$box/wrong-hash.sh"
sed 's/^version=.*/version=97.0.0/' "$current" >"$box/missing.sh"
refuses() { # <script> <reason>
    local dir
    for dir in "$box/kept" "$box/empty"; do
        if into "$dir" "$1"; then fail "$2: installed anyway"; fi
        has "bad download explained" "$out" "$2"
    done
    [[ -z $(files "$box/empty") ]] || fail "$2: left $(files "$box/empty")"
    [[ $(files "$box/kept") == ".mx-receipt mx " && $(cat "$box/kept/.mx-receipt") == "$before" ]] ||
        fail "$2: changed the installed files"
    cmp -s "$box/mx-old" "$box/kept/mx" || fail "$2: changed the installed mx"
}
refuses "$box/wrong-hash.sh" "doesn't match its expected SHA-256"
refuses "$box/missing.sh" "the download failed"
refuses "$box/install-98.0.0.sh" "library not found"
refuses "$box/install-97.0.1.sh" "doesn't run on this machine"

# Whatever else is called mx stays, and is never run
left_alone() { # <name> <folder>
    if into "$2" "$current"; then fail "replaced $1"; fi
    has "$1 explained" "$out" "$2/mx already exists"
    no_download "$1"
}
mkdir -p "$box/theirs" "$box/link" "$box/dangling" "$box/folder/mx" "$box/changed"
printf '#!/bin/sh\ntouch "%s"\n' "$box/was-run" >"$box/theirs/mx"
chmod +x "$box/theirs/mx"
cp "$box/theirs/mx" "$box/theirs-copy"
left_alone "an unrelated mx" "$box/theirs"
cmp -s "$box/theirs-copy" "$box/theirs/mx" || fail "unrelated mx was changed"
[[ ! -e $box/was-run ]] || fail "unrelated mx was run"
# Even our own mx, when it's reached through a link
ln -s "$bin/mx" "$box/link/mx"
cp "$bin/.mx-receipt" "$box/link/.mx-receipt"
left_alone "a link" "$box/link"
[[ $(readlink "$box/link/mx") == "$bin/mx" ]] || fail "link was changed"
ln -s "$box/nowhere" "$box/dangling/mx"
left_alone "a dangling link" "$box/dangling"
[[ $(readlink "$box/dangling/mx") == "$box/nowhere" && ! -e $box/nowhere ]] || fail "dangling link was changed"
left_alone "a folder" "$box/folder"
[[ -z $(files "$box/folder/mx") ]] || fail "folder was changed"
into "$box/changed" "$old" || fail "old version: $out"
echo "# edited" >>"$box/changed/mx"
left_alone "an edited mx" "$box/changed"
[[ $(tail -n 1 "$box/changed/mx") == "# edited" ]] || fail "edited mx was changed"

# An mx that appears during the download stays too
mkdir "$box/busy"
if ARRIVES="$box/busy/mx" into "$box/busy" "$current"; then fail "replaced an mx that just appeared"; fi
[[ $(cat "$box/busy/mx") == "someone else's mx" && $(files "$box/busy") == "mx " ]] ||
    fail "mx that just appeared was changed, or files were left: $(files "$box/busy")"

# So does a file that only shares the receipt's name
mkdir "$box/notes"
echo "my notes" >"$box/notes/.mx-receipt"
if into "$box/notes" "$current"; then fail "ignored a strange receipt"; fi
has "strange receipt explained" "$out" "isn't a receipt this script can read"
[[ $(cat "$box/notes/.mx-receipt") == "my notes" ]] || fail "strange receipt was changed"

# Folders have to be full paths
if into "some/folder" "$current"; then fail "accepted a relative folder"; fi
has "relative folder explained" "$out" "must be a full path"

hasnt "no leftovers" "$(find "$box" -name '.mx-install.*')" ".mx-install."
echo "PASS bootstrap install, update, refusals and cut-off script"
