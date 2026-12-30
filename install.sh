#!/bin/sh
# Keep the invocation last: a truncated pipe must not start an installation.
mose_install() (
    set -eu
    die() { echo "mose: $*" >&2; exit 1; }
    fetch() { curl -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 120 "$@"; }
    releases=https://github.com/moseoh/mose/releases
    version=${1:-}
    target=${2:-${HOME:?}/.local/bin/mose}
    if [ -z "$version" ]; then
        url=$(fetch -o /dev/null -w '%{url_effective}' "$releases/latest")
        case $url in
            "$releases/tag/v"*) version=${url##*/v} ;;
            *) die 'Cannot resolve the latest stable release' ;;
        esac
    fi
    case $version in *[!0-9.]*) die 'Expected X.Y.Z' ;; esac
    printf '%s\n' "$version" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' || die 'Expected X.Y.Z'
    case $(uname -sm) in
        'Darwin arm64') platform=macos-arm64 ;;
        'Linux x86_64') platform=linux-x86_64 ;;
        'Linux aarch64'|'Linux arm64') platform=linux-arm64 ;;
        *) die 'Supported: macOS arm64, Linux x86_64 or arm64' ;;
    esac
    case $target in /*/mose) ;; *) die 'Expected an absolute path ending in /mose' ;; esac
    dir=${target%/*}
    mkdir -p "$dir"
    if [ -L "$target" ] || { [ -e "$target" ] && [ ! -f "$target" ]; }; then die "Not a regular file: $target"; fi
    tmp=$(mktemp -d "$dir/.mose.XXXXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    trap 'exit 1' HUP INT TERM
    asset=mose-$platform.tar.gz
    base=$releases/download/v$version
    fetch -o "$tmp/sums" "$base/SHA256SUMS.txt"
    fetch -o "$tmp/archive" "$base/$asset"
    expected=$(awk -v asset="$asset" '$2==asset {print $1}' "$tmp/sums")
    if command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum < "$tmp/archive")
    else
        actual=$(shasum -a 256 < "$tmp/archive")
    fi
    [ "${actual%% *}" = "$expected" ] || die 'SHA-256 mismatch'
    tar -xOzf "$tmp/archive" mose > "$tmp/mose"
    chmod 755 "$tmp/mose"
    reported=$("$tmp/mose" --version)
    [ "$reported" = "mose $version" ] || die 'Unexpected binary version'
    mv -f "$tmp/mose" "$target"
    printf 'Installed mose %s (%s) at %s\n' "$version" "$platform" "$target"
    case :${PATH:-}: in *:"$dir":*) ;; *) echo "Add $dir to PATH to run mose." >&2 ;; esac
)

mose_install "${1:-}"
