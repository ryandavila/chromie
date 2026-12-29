#!/bin/bash
# Operator-only check. No remote setup, fetch, push or saved Git configuration.
set -euo pipefail
umask 077
ulimit -c 0
export PATH=/usr/bin:/bin LC_ALL=C
if [[ $# -lt 1 || $# -gt 2 || ( $# == 2 && $2 != --repeat ) ||
      ! $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*\.[a-zA-Z]+$ ]]; then
    echo 'Usage: bash scripts/check-tangled-read.sh HANDLE [--repeat]' >&2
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
        "$@" ls-remote --refs -- "$origin/$did" </dev/null >/dev/null 2>&1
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
    if probe; then
        echo anonymous_readable
        exit 2
    fi
    if probe -c "credential.$origin.helper=$helper"; then
        if [[ -f requested && -f accepted ]]; then
            echo authenticated_read
            exit 0
        fi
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
