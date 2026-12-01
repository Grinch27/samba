#!/bin/bash
# Candidate: exact SYSTEM mapping and child session wrapper from passing SCM probe.
# Validate formal management entry points on disposable runner before release.
# State and password request files must be protected by native administrator ACL.
set -eEuo pipefail
export PATH=/usr/bin:/bin
work=/etc/samba/manager
system_dir=$(cygpath -u -S)
"$system_dir/whoami.exe" /user /fo csv /nh | grep -F '"S-1-5-18"' >/dev/null
hold_for_stop() {
    trap 'exit 0' TERM INT
    for attempt in $(seq 1 120); do sleep 1; done
    exit 1
}
if [ ! -f "$work/mapping-ready" ]; then
    /bin/bash --noprofile --norc "$work/map.sh"
    touch "$work/mapping-ready"
    hold_for_stop
fi
set -eEuo pipefail
trap 'printf "Protocol initialization failed at line %s (uid=%s gid=%s)\n" "$LINENO" "$(id -u)" "$(id -g)" >&2' ERR
export PATH=/usr/bin:/bin
[[ $(id -u) == 0 && $(id -g) == 0 ]]
[[ $(getent passwd 0) == *S-1-5-18* ]]
entry=$(getent passwd smbshare)
uid=$(cut -d: -f3 <<< "$entry")
[[ "$uid" =~ ^[0-9]+$ && "$uid" != 0 && "$uid" != 18 ]]
guest_uid=$(getent passwd nobody | cut -d: -f3)
[[ "$guest_uid" =~ ^[0-9]+$ && "$guest_uid" != 0 && "$guest_uid" != 18 && "$guest_uid" != "$uid" ]]
printf 'Separate internal guest UID PASS\n'
[[ $(stat -c '%u' /smb) == "$uid" ]]
[[ $(stat -c '%a' /smb) =~ ^[0-7]*[2367][0-7][0-7]$ ]]
printf 'Dedicated POSIX share owner and owner-write mode PASS\n'

config=/etc/samba/smb.conf
testparm -s "$config" >/dev/null
if [ -f "$work/password-only" ]; then
    IFS= read -r secret < "$work/password.pending"
    [[ -n "$secret" ]]
    args=()
    if [ ! -s /var/lib/samba/private/passdb.tdb ]; then args+=(-a); fi
    printf '%s\n%s\n' "$secret" "$secret" | smbpasswd -L -s "${args[@]}" -c "$config" smbshare
    unset secret
    test -s /var/lib/samba/private/passdb.tdb
    rm -- "$work/password.pending"
    touch "$work/password-ready"
    hold_for_stop
fi
[[ ! -e "$work/password.pending" && ! -e "$work/password-only" ]]
test -s /var/lib/samba/private/passdb.tdb
port=$(cat "$work/port")
case "$port" in 445|1445) ;; *) exit 1 ;; esac
interfaces=$(testparm -s --parameter-name=interfaces "$config" 2>/dev/null)
args=()
case "$interfaces" in
    '127.0.0.1 ::1'|'127.0.0.1, ::1')
        args+=('--option=interfaces=127.0.0.1/30 ::1/ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffc')
        ;;
esac
smbd --daemon --foreground --debug-stdout -s "$config" -p "$port" \
    --option='case sensitive=yes' "${args[@]}" \
    </dev/null >> /var/log/samba/service.log 2>&1 &
pid=$!
stop_server() {
    trap '' TERM INT
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" || {
        rc=$?
        [[ "$rc" == 143 ]] || exit "$rc"
    }
    printf 'SCM wrapper stopped smbd\n'
    exit 0
}
trap stop_server TERM INT
# A spontaneous smbd failure is not a successful service stop.
wait "$pid"
