#!/bin/bash
# Run only synthetic jobs in private storage. Never enable or replace a unit.
set -euo pipefail
umask 077
ulimit -c 0
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C

fail() { echo "drill: $*" >&2; exit 1; }
[[ $EUID != 0 && $# == 1 ]] || fail "Run as your development user with --user or --system."
project=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[[ -x $project/chromie ]] || fail "Build ./chromie first."
cd /

admin=()
actor=()
manager=()
case "$1" in
    --user)
        manager=(--user)
        parent=/run/user/$EUID
        units=$parent/systemd/user
        echo "User timer rehearsal only. Service-account and mount isolation checks omitted."
        ;;
    --system)
        [[ $(getent passwd chromie | cut -d: -f6,7) == /var/lib/chromie:/usr/sbin/nologin &&
           $(id -u chromie) -gt 0 && $(id -Gn chromie) == chromie ]] ||
            fail "Expected a dedicated chromie user and group with a nologin shell."
        sudo -n -v || fail "Run sudo -v in this terminal first."
        admin=(sudo -n)
        actor=(sudo -n -u chromie)
        parent=/srv
        units=/run/systemd/system
        ;;
    *) fail "Expected --user or --system." ;;
esac

control() {
    "${admin[@]}" timeout 45 systemctl "${manager[@]}" --no-ask-password --no-pager "$@"
}

[[ -d $units ]] || fail "No runtime unit directory for this manager."
base=$("${admin[@]}" mktemp -d "$parent/chromie-drill.XXXXXXXX")
name=${base##*/}
work=$base/work
stage=
service_created=no
timer_created=no
echo "Temporary drill: $name"
cleanup() {
    local result=$?
    trap - EXIT ERR
    if [[ $timer_created == yes ]]; then
        control stop "$name.timer" || result=1
        control clean --what=state "$name.timer" || result=1
        "${admin[@]}" rm -f -- "$units/$name.timer" || result=1
    fi
    if [[ $service_created == yes ]]; then
        control stop "$name.service" || result=1
        # An interrupted drill may still have the intentional outage recorded.
        if control is-failed --quiet "$name.service"; then
            control reset-failed "$name.service" || result=1
        fi
        "${admin[@]}" rm -f -- "$units/$name.service" || result=1
    fi
    "${admin[@]}" rm -rf --one-file-system -- "$base" || result=1
    if [[ -n $stage ]]; then rm -rf -- "$stage" || result=1; fi
    if (( result == 0 )); then echo "Drill passed and temporary files removed."; fi
    exit "$result"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
trap 'echo "drill: failed at line $LINENO" >&2' ERR
stage=$(mktemp -d /tmp/chromie-units.XXXXXXXX)

if [[ $1 == --system ]]; then
    sudo -n chgrp chromie "$base"
    sudo -n chmod 0750 "$base"
    sudo -n install -d -m 0700 -o chromie -g chromie "$work"
else
    mkdir "$work"
fi
"${admin[@]}" install -m 0755 "$project/chromie" "$base/chromie"

fixture() {
    "${actor[@]}" env -i HOME="$work" PATH=/usr/bin:/bin LC_ALL=C GIT_ALLOW_PROTOCOL=file \
        GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 \
        timeout 30 "$@"
}
repo_git() {
    fixture git -c core.hooksPath=/dev/null -c credential.helper= -c user.name=Fixture \
        -c user.email=fixture@example.invalid -C "$work/$1" "${@:2}" 2>/dev/null
}
capture() { fixture "$base/chromie" "$@"; }
store=$work/stores/42
replica=$work/replicas/42
fixture mkdir -m 0700 "$work/stores" "$work/replicas" "$work/sources"
repo_git sources init -q --template= -b main source
source=$work/sources/source
printf 'synthetic\n' | fixture tee "$source/sample" >/dev/null
repo_git sources/source add sample
repo_git sources/source commit -qm initial
repo_git sources/source tag -a v1 -m initial
capture backup-local "$source" "$store"
capture replicate-local "$store" "$replica"
printf '{"version":1,"min_free_bytes":1073741824,"repositories":[{"id":42,"source":"%s","replica":"%s"}]}\n' \
    "$source" "$replica" | fixture tee "$work/stores/jobs.json" >/dev/null
fixture chmod 0600 "$work/stores/jobs.json"
fixture test -w "$work/sources"

# Keep the real service restrictions in the system drill. A user manager
# cannot enforce them all, so exercise scheduling separately there.
sed -e "s|/srv/chromie|$work|g" -e "s|/usr/local/bin/chromie|$base/chromie|" \
    -e 's/^TimeoutStartSec=.*/TimeoutStartSec=35s/' \
    "$project/systemd/chromie-local.service" > "$stage/$name.service"
if [[ $1 == --system ]]; then
    cat >>"$stage/$name.service" <<EOF
ExecStartPre=/usr/bin/test ! -w $work/sources
ExecStartPre=/usr/bin/test -w $store
ExecStartPre=/usr/bin/test -w $replica
ExecStartPre=/usr/bin/grep -q ^NoNewPrivs:.*1 /proc/self/status
ExecStartPre=/usr/bin/grep -q ^CapBnd:.*0000000000000000 /proc/self/status
EOF
else
    sed -i -E '/^(User|Group|RequiresMountsFor|Private.*|Protect.*|ReadWritePaths|CapabilityBoundingSet)=/d' "$stage/$name.service"
fi

# Two UTC instants, no recurring schedule. Miss the second while stopped.
first=$(($(date +%s) + 7))
second=$((first + 9))
sed -e "s|chromie-local.service|$name.service|" -e 's/^AccuracySec=.*/AccuracySec=1s/' \
    -e "s|^OnCalendar=.*|OnCalendar=$(date -ud "@$first" '+%F %T UTC')\nOnCalendar=$(date -ud "@$second" '+%F %T UTC')|" \
    "$project/systemd/chromie-local.timer" > "$stage/$name.timer"
# Publish each complete file without overwriting a previous unit.
"${admin[@]}" install -m 0644 "$stage/$name.service" "$stage/$name.timer" "$base/"
"${admin[@]}" ln -sT "$base/$name.service" "$units/$name.service"
service_created=yes
"${admin[@]}" ln -sT "$base/$name.timer" "$units/$name.timer"
timer_created=yes

# A failed job must fail the unit without advancing the primary.
fixture cp "$store/last-verified.json" "$work/before"
fixture mv "$source" "$work/offline"
if control start "$name.service" 2>/dev/null; then fail "Missing source was accepted."; fi
[[ $(control show -p ExecMainStatus --value "$name.service") == 2 ]]
fixture cmp -s "$work/before" "$store/last-verified.json"
fixture mv "$work/offline" "$source"
echo "Source outage preserved checkpoint and returned 2."

wait_for_copy() {
    local deadline=$((SECONDS + 12))
    until [[ $(repo_git replicas/42/repo.git rev-parse main) == "$1" ]] &&
          [[ $(control show -p ActiveState --value "$name.service") == inactive ]]; do
        (( SECONDS < deadline )) || fail "Timer did not finish replication."
        sleep 0.25
    done
    if control is-failed --quiet "$name.service"; then fail "Timer service failed."; fi
    capture verify-local "$store" "$replica"
}

repo_git sources/source commit --allow-empty -qm scheduled
scheduled=$(repo_git sources/source rev-parse HEAD)
(( $(date +%s) < first )) || fail "Missed setup deadline."
control start "$name.timer"
wait_for_copy "$scheduled"
control stop "$name.timer"
(( $(date +%s) < second )) || fail "Timer did not stop before the second event."
repo_git sources/source commit --allow-empty -qm catch-up
tip=$(repo_git sources/source rev-parse HEAD)
while (( $(date +%s) <= second )); do sleep 0.25; done
[[ $(repo_git replicas/42/repo.git rev-parse main) == "$scheduled" ]]
control start "$name.timer"
wait_for_copy "$tip"
control stop "$name.timer"
echo "Scheduled run and persistent catch-up passed."

refs=$(repo_git sources/source for-each-ref --format='%(refname) %(objectname)')
fixture mv "$source" "$work/offline"
capture restore-local "$store" 3 "$work/primary.git"
fixture mv "$store" "$work/unavailable"
capture restore-replica "$replica" "$work/secondary.git"
for copy in primary.git secondary.git; do
    repo_git "$copy" fsck --full >/dev/null
    [[ $(repo_git "$copy" for-each-ref --format='%(refname) %(objectname)') == "$refs" ]]
    [[ $(repo_git "$copy" show HEAD:sample) == synthetic ]]
done
echo "Both restores passed full fsck and matched the source refs and file."
