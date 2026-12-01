set -eEuo pipefail
trap 'printf "Mapping failed at line %s\n" "$LINENO" >&2' ERR
export PATH=/usr/bin:/bin
# Native wrapper verifies SYSTEM before invoking this script.
system=$(getent passwd 18)
[[ $(id -u) == 18 && "$system" == *S-1-5-18* ]]
account=$(getent passwd smbshare)
[[ -n "$account" && "$account" != *S-1-5-18* ]]
printf 'Native SYSTEM uid=%s; share account uid=%s\n' "$(id -u)" "$(cut -d: -f3 <<< "$account")"
# A fresh process tree is required to read the new files/db mapping.
# Only the genuine SYSTEM SID is mapped to uid/gid 0 in this isolated root.
group=$(getent group 18)
[[ "$group" == *S-1-5-18* ]]
printf '%s\n' "$system" | awk -F: 'BEGIN {OFS=":"} {$1="root";$3=0;$4=0;print}' > /etc/passwd
printf '%s\n' "$account" >> /etc/passwd
guest=$(getent passwd smbguest)
[[ -n "$guest" && "$guest" != *S-1-5-18* ]]
printf '%s\n' "$guest" | awk -F: 'BEGIN {OFS=":"} {$1="nobody";print}' >> /etc/passwd
printf '%s\n' "$group" | awk -F: 'BEGIN {OFS=":"} {$1="root";$3=0;print}' > /etc/group
printf 'passwd: files db\ngroup: files db\n' > /etc/nsswitch.conf
