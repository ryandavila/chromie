#!/bin/bash
# Operator-only check. No remote setup, fetch, push or saved Git configuration.
set -euo pipefail
umask 077
ulimit -c 0
export PATH=/usr/bin:/bin LC_ALL=C
if [[ $# -lt 1 || $# -gt 2 || ( $# == 2 && $2 != --repeat && $2 != --format ) ||
      ! $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*\.[a-zA-Z]+$ ]]; then
    echo 'Usage: bash scripts/check-tangled-read.sh HANDLE [--repeat | --format]' >&2
    exit 3
fi
read -rsp 'Repository DID (did:plc:...): ' did
echo >&2
if [[ ! $did =~ ^did:plc:[a-z2-7]{24}$ ]]; then
    echo 'Invalid repository DID.' >&2
    exit 3
fi

# Keep the private target out of sudo arguments. Only the service user runs
# the probe, with its own OAuth state and an otherwise clean environment.
cd /
sudo -H -u chromie /usr/bin/env -i HOME=/var/lib/chromie PATH=/usr/local/bin:/usr/bin:/bin LC_ALL=C /bin/bash -c '
set -euo pipefail
umask 077
ulimit -c 0
read -r TANGLED_USER did mode
export TANGLED_USER
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0
export GIT_ALLOW_PROTOCOL=https GIT_ASKPASS=/bin/false
origin=https://knot1.tangled.sh
probe() {
    timeout -k 3 40 git -c core.hooksPath=/dev/null -c credential.helper= \
        -c http.followRedirects=false -c http.sslVerify=true -c http.proxy= \
        "$@" 2>/dev/null
}
list_refs() {
    probe "$@" ls-remote --refs -- "$origin/$did" </dev/null >/dev/null
}
# Ask the Git HTTPS helper for its parsed listing metadata. Protocol v0
# includes capabilities even for an empty repository. Never print the refs.
read_format() {
    local reply
    reply=$(printf "capabilities\noption object-format true\nlist\n\n" |
        probe "$@" -c protocol.version=0 remote-https probe "$origin/$did" |
        grep -a "^:object-format " | head -c 80) || return 1
    case "$reply" in
        ":object-format sha1") echo sha1 ;;
        ":object-format sha256") echo sha256 ;;
        *) return 1 ;;
    esac
}
# Record only the credential protocol operations. Git owns the credential pipe.
helper="!f() {
    case \"\$1\" in
        get) touch requested ;;
        store) touch accepted ;;
    esac
    exec /usr/local/bin/tangled git credential \"\$1\"
}; f"

# A fresh bare repo per pass prevents marker files carrying over. The
# subprocess removes it before the wait, including on a failed check.
check_once() (
    work=$(mktemp -d /tmp/chromie-read.XXXXXXXX)
    cleanup() { rm -rf -- "$work"; }
    trap cleanup EXIT
    cd "$work"
    timeout 10 git init --bare --template= --quiet . </dev/null >/dev/null 2>&1 || {
        echo bare_init_failed
        exit 3
    }
    if list_refs; then
        echo anonymous_readable
        exit 2
    fi
    auth=(-c "credential.$origin.helper=$helper")
    result=""
    if [[ $mode == --format ]]; then
        if format=$(read_format "${auth[@]}"); then result="object_format=$format"; fi
    elif list_refs "${auth[@]}"; then
        result=authenticated_read
    fi
    if [[ -n $result && -f requested && -f accepted ]]; then
        echo "$result"
        exit 0
    elif [[ -n $result || -f accepted ]]; then
        echo inconclusive
    elif [[ -f requested ]]; then
        echo helper_read_failed
    else
        echo no_credential_request
    fi
    exit 2
)

check_once
if [[ $mode == --repeat ]]; then
    echo "Waiting five minutes before the second read." >&2
    sleep 300
    check_once
    echo repeat_read_ok
fi
' <<< "$1 $did ${2:-once}"
