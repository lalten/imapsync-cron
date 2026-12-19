#!/bin/sh
# Sets up cron for the nightly imapsync job, then runs the given command.
# Any command other than "cron" (e.g. `imapsync --version`, `sh`) runs as-is.
set -eu

if [ "${1:-}" != "cron" ]; then
	exec "$@"
fi

missing=""
for v in IMAPSYNC_HOST1 IMAPSYNC_USER1 IMAPSYNC_PASSWORD1 IMAPSYNC_HOST2 IMAPSYNC_USER2 IMAPSYNC_PASSWORD2; do
	eval "val=\${$v:-}"
	[ -n "$val" ] || missing="$missing $v"
done
if [ -n "$missing" ]; then
	echo "entrypoint: required environment variable(s) not set:$missing" >&2
	exit 1
fi

# cron starts jobs with an empty environment, so hand the IMAPSYNC_* variables
# (and TZ) to the job through a root-only file, safely shell-quoted.
quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

envfile=/run/imapsync/env
mkdir -p /run/imapsync
umask 077
: >"$envfile"
for name in $(env | sed -n 's/^\(IMAPSYNC_[A-Za-z0-9_]*\)=.*/\1/p' | sort -u) TZ; do
	eval "isset=\${$name+x}"
	[ -n "$isset" ] || continue
	eval "val=\${$name}"
	printf 'export %s=%s\n' "$name" "$(quote "$val")" >>"$envfile"
done
umask 022

case "$CRON_SCHEDULE" in
*"
"*)
	echo "entrypoint: CRON_SCHEDULE must be a single line" >&2
	exit 1
	;;
esac

cat >/etc/cron.d/imapsync <<EOF
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
$CRON_SCHEDULE root /usr/local/bin/imapsync-job >/proc/1/fd/1 2>/proc/1/fd/2
EOF
chmod 0644 /etc/cron.d/imapsync

echo "entrypoint: imapsync scheduled at '$CRON_SCHEDULE' (TZ=${TZ:-UTC})"

case "$RUN_ON_START" in
true | 1 | yes) /usr/local/bin/imapsync-job & ;;
esac

exec "$@"
