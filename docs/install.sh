#!/usr/bin/env bash
# Install mx, or update a copy this script installed earlier.
#     curl -fsSL https://robinsadeghpour.github.io/mx-agents/install.sh | bash
# It goes to ~/.local/bin/mx. To pick another folder, use its full path:
#     curl -fsSL https://robinsadeghpour.github.io/mx-agents/install.sh | MX_INSTALL_DIR=/your/folder bash
#
# No sudo, no shell settings, no hooks. An mx this script didn't install, or one that has
# changed since, is never run or replaced. To tell, it keeps a receipt beside mx, .mx-receipt:
#     mx-install-receipt 1
#     version 0.1.1
#     sha256 <SHA-256 of the installed mx>
#     previous <SHA-256 of the mx it replaced, only after an update>
#
# Everything runs from the last line, so a download that stops early does nothing.
set -euo pipefail

version=0.1.1
# SHA-256 of the compressed release files
sha_macos=bf8f0eadefe6f26a6ac2cd2aa03c42438699c4aceaf9e24a441d56f87437350c
sha_linux_x86_64=2aa349d1663f7599479e3e2d86ef73cbc486f929992db4cf8bc1f2b45afdc739
sha_linux_arm64=95ea09fbe643fa624cd4a5d0a782c4c92b65670005f169cec1d58d14c445b143

project=https://github.com/robinsadeghpour/mx-agents
installer=https://robinsadeghpour.github.io/mx-agents/install.sh
stage=''

die() { echo "mx install: $*" >&2; exit 1; }
cleanup() { if [[ -n $stage ]]; then rm -rf "$stage"; fi; }

# sha256 <file>: reads the file as input, so odd names can't change the output
sha256() {
    local sum
    if command -v sha256sum >/dev/null; then sum=$(sha256sum <"$1") || return 1
    else sum=$(shasum -a 256 <"$1") || return 1; fi
    sum=${sum%% *}
    [[ $sum =~ ^[0-9a-f]{64}$ ]] || return 1
    echo "$sum"
}

# newer <a> <b>: is version a later than version b?
newer() {
    local -a a b
    local i
    IFS=. read -r -a a <<<"$1"
    IFS=. read -r -a b <<<"$2"
    for i in 0 1 2; do
        if ((10#${a[i]} > 10#${b[i]})); then return 0; fi
        if ((10#${a[i]} < 10#${b[i]})); then return 1; fi
    done
    return 1
}

read_receipt() {
    local key value format=''
    receipt_version='' receipt_sha='' receipt_previous=''
    if [[ ! -e $receipt && ! -L $receipt ]]; then return 0; fi
    if [[ -f $receipt && ! -L $receipt && -r $receipt ]]; then
        while read -r key value; do
            case $key in
                mx-install-receipt) format=$value ;;
                version) receipt_version=$value ;;
                sha256) receipt_sha=$value ;;
                previous) receipt_previous=$value ;;
            esac
        done <"$receipt"
    fi
    [[ $format == 1 && $receipt_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ &&
       $receipt_sha =~ ^[0-9a-f]{64}$ && ( -z $receipt_previous || $receipt_previous =~ ^[0-9a-f]{64}$ ) ]] ||
        die "$receipt isn't a receipt this script can read. Move it away and try again."
}

# Leaves the hash of our own installed mx in $old, or nothing if there is no mx yet.
# Stops at anything else.
check_existing() {
    old=''
    read_receipt
    if [[ ! -e $dest && ! -L $dest ]]; then return 0; fi
    if [[ -f $dest && ! -L $dest ]]; then old=$(sha256 "$dest") || old=''; fi
    if [[ -n $old && ($old == "$receipt_sha" || $old == "$receipt_previous") ]]; then return 0; fi
    die "$dest already exists and isn't an unchanged copy from this script, so it was left alone.
Move it away, or choose another folder:
    curl -fsSL $installer | MX_INSTALL_DIR=/your/folder bash"
}

path_hint() {
    local found
    case ":$PATH:" in
        *":$dir:"*)
            found=$(command -v mx || true)
            if [[ -n $found && ! $found -ef $dest ]]; then
                echo "Your shell finds $found first. Put $dir earlier in PATH to use this one."
            fi ;;
        *)
            echo "$dir isn't on your PATH. Add this line to your shell's startup file,"
            echo "such as ~/.zshrc or ~/.bashrc, then open a new terminal:"
            # shellcheck disable=SC2016 # The user expands PATH when they paste this.
            printf '    export PATH=%q:"$PATH"\n' "$dir" ;;
    esac
}

main() {
    local os arch target want new reply dir dest receipt old
    local receipt_version receipt_sha receipt_previous

    os=$(uname -s) arch=$(uname -m)
    case "$os $arch" in
        "Darwin arm64" | "Darwin x86_64") target=macos-universal want=$sha_macos ;;
        "Linux x86_64" | "Linux amd64") target=linux-x86_64 want=$sha_linux_x86_64 ;;
        "Linux aarch64" | "Linux arm64") target=linux-arm64 want=$sha_linux_arm64 ;;
        *) die "there is no ready-made mx for $os on $arch. To build it yourself, see $project" ;;
    esac

    dir=${MX_INSTALL_DIR:-}
    if [[ -z $dir ]]; then
        [[ -n ${HOME:-} ]] || die "HOME isn't set. Set MX_INSTALL_DIR to a full path."
        dir=$HOME/.local/bin
    fi
    [[ $dir == /* ]] || die "MX_INSTALL_DIR must be a full path, starting with /. It is: $dir"
    while [[ $dir == ?*/ ]]; do dir=${dir%/}; done
    dest=$dir/mx receipt=$dir/.mx-receipt

    check_existing
    if [[ -n $old && $old == "$receipt_sha" ]]; then
        if newer "$receipt_version" "$version"; then
            echo "$dest is mx $receipt_version, newer than this script's $version. Nothing changed."
            return 0
        elif [[ $receipt_version == "$version" && -x $dest ]]; then
            echo "mx $version is already installed at $dest."
            path_hint
            return 0
        fi
    fi

    # Work in a private folder beside mx, so the last step is a single move on one disk.
    mkdir -p "$dir" || die "couldn't create $dir"
    trap cleanup EXIT
    trap 'exit 130' HUP INT TERM
    stage=$(mktemp -d "$dir/.mx-install.XXXXXX") || die "couldn't write to $dir"

    echo "Downloading mx $version for $target"
    curl -q -fsSL --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 20 --retry 2 \
        -o "$stage/mx.gz" "$project/releases/download/v$version/mx-$target.gz" </dev/null ||
        die "the download failed. Nothing was installed."
    [[ $(sha256 "$stage/mx.gz") == "$want" ]] ||
        die "the download doesn't match its expected SHA-256. Nothing was installed."
    gzip -dc <"$stage/mx.gz" >"$stage/mx" || die "couldn't unpack the download. Nothing was installed."
    chmod 755 "$stage/mx"
    if ! reply=$("$stage/mx" --version 2>&1 </dev/null) || [[ $reply != "mx $version" ]]; then
        die "the downloaded mx doesn't run on this machine. Nothing was installed. It said:
$reply
To build it yourself, see $project"
    fi
    new=$(sha256 "$stage/mx") || die "couldn't read the unpacked mx. Nothing was installed."

    # Look again, since the download took a while. The receipt goes first and covers both the
    # old and new mx, so stopping between the two moves still leaves a copy we recognize.
    check_existing
    {
        echo "mx-install-receipt 1"
        echo "version $version"
        echo "sha256 $new"
        if [[ -n $old && $old != "$new" ]]; then echo "previous $old"; fi
    } >"$stage/receipt" || die "couldn't write to $dir"
    mv -f "$stage/receipt" "$receipt" || die "couldn't write $receipt"
    if [[ -n $old ]]; then
        mv -f "$stage/mx" "$dest" || die "couldn't update $dest"
        echo "Updated $dest to mx $version."
    else
        # Unlike mv, ln refuses if something appeared there in the meantime.
        ln "$stage/mx" "$dest" || die "couldn't create $dest"
        echo "Installed mx $version at $dest."
    fi
    path_hint
}

main "$@"
