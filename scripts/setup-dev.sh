#!/bin/sh
# Bootstrap the compiler before Blood itself is available. Never run as root.
set -eu
umask 077
export LC_ALL=C

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

[ "$#" -le 1 ] || fail "Usage: $0 [--check | --install]"
case "${1-}" in
    ''|--check) install=no ;;
    --install) install=yes ;;
    *) fail "Usage: $0 [--check | --install]" ;;
esac
[ "$(id -u)" != 0 ] || fail "Run as your development user, without sudo."
case "${HOME-}" in /*) ;; *) fail "Set HOME to an absolute path." ;; esac
CDPATH='' cd "$(dirname "$0")/.."
. /etc/os-release
[ "$ID:$VERSION_ID" = ubuntu:24.04 ] || fail "This setup targets Ubuntu 24.04."
version=$(sed -nE 's/^[[:space:]]*toolchain:[[:space:]]*"([0-9]+\.[0-9]+\.[0-9]+)"[[:space:]]*$/\1/p' package.blood)
# Review the tagged installer and update its digest when changing the pin.
[ "$version" = 0.0.25 ] || fail "No reviewed installer for the package.blood pin."
digest=274a4dcb8b763c0f565110f77aa764f26b1d46dd071cbed569ecf195ede8adb3

set --
for package in ca-certificates clang coreutils curl git util-linux; do
    if [ "$(dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null || true)" != installed ]; then
        set -- "$@" "$package"
    fi
done
if [ "$#" -gt 0 ]; then
    printf 'Missing Ubuntu packages: %s\n' "$*"
    [ "$install" = yes ] || exit 1
    sudo -n /usr/bin/apt-get -o Acquire::Retries=2 -o Acquire::http::Timeout=30 \
        install -y --no-remove --no-install-recommends "$@" </dev/null
fi
major=$(/usr/bin/clang -dumpversion)
[ "${major%%.*}" -ge 16 ] || fail "Clang 16 or newer is required."
/usr/bin/git --version
/usr/bin/curl -q --version | awk 'NR == 1 {print $1, $2}'
printf 'clang %s\n' "$major"
[ -x /usr/bin/df ] && [ -x /usr/bin/flock ] || fail "Missing df or flock."

# Never let a version check trigger Blood's automatic toolchain download.
export BLOOD_TOOLCHAIN_AUTO=0 BLOOD_CALLS=off
unset BLOOD_TOOLCHAIN
if [ "$install" = yes ] && ! command -v blood >/dev/null; then
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) ;;
        *) export PATH="$HOME/.local/bin:$PATH"
           printf '%s\n' 'For this shell, run: export PATH="$HOME/.local/bin:$PATH"' ;;
    esac
fi
has_pin() {
    result=$(timeout 10 blood --version 2>/dev/null) || return 1
    case "$result" in
        "blood $version"|"blood $version "*) return 0 ;;
        *) return 1 ;;
    esac
}

if has_pin; then
    printf '%s\n' "$result"
    exit 0
fi
if [ "$install" = yes ]; then
    tmp=$(mktemp -d /tmp/chromie-dev.XXXXXXXX)
    trap 'rm -rf -- "$tmp"' EXIT
    trap 'exit 1' HUP INT TERM
    /usr/bin/curl -q -fsS --proto '=https' --max-time 30 --max-filesize 1048576 \
        "https://raw.githubusercontent.com/anomalyco/blood/v$version/tools/install/install.sh" -o "$tmp/install.sh"
    printf '%s  %s\n' "$digest" "$tmp/install.sh" | sha256sum --check --status || fail "Unexpected Blood installer."

    # Preserve an existing default. Blood selects the pinned version in this project.
    set --
    if command -v blood >/dev/null || [ -L "$HOME/.blood/default" ]; then
        set -- --no-default
    fi
    env -i PATH=/usr/bin:/bin HOME="$tmp" TMPDIR="$tmp" timeout -k 10 600 \
        /bin/sh "$tmp/install.sh" --root "$HOME/.blood" --version "$version" "$@"
    if ! command -v blood >/dev/null && [ ! -L "$HOME/.local/bin/blood" ]; then
        mkdir -p "$HOME/.local/bin"
        ln -sT "$HOME/.blood/bin/blood" "$HOME/.local/bin/blood"
    fi
    has_pin || fail "Blood $version unavailable. Check PATH for ~/.local/bin or ~/.blood/bin."
    printf '%s\n' "$result"
else
    fail "Blood $version unavailable. Check PATH or run $0 --install."
fi
