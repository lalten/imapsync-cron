#!/usr/bin/env bash
# End-to-end test: sync a message between two throwaway Dovecot servers,
# once by hand (imapsync-job) and once more when cron fires.
#
#   IMAGE=imapsync-cron:dev test/test.sh            # docker
#   ENGINE=podman IMAGE=imapsync-cron:dev test/test.sh
set -euo pipefail

ENGINE="${ENGINE:-docker}"
IMAGE="${IMAGE:?set IMAGE to the image under test}"
DOVECOT_IMAGE="${DOVECOT_IMAGE:-docker.io/dovecot/dovecot:2.4.5}"
EXPECTED_VERSION="${EXPECTED_VERSION:-}"
# Quotes, spaces and $ make sure the env handoff to cron is properly quoted.
PASSWORD="p'a\"ss w\$rd"
ID="imapsync-test-$$"

fail() { echo "FAIL: $*" >&2; exit 1; }
cleanup() {
	"$ENGINE" rm -f "$ID-sync" "$ID-src" "$ID-dst" >/dev/null 2>&1 || true
	"$ENGINE" network rm "$ID" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "== imapsync version"
version="$("$ENGINE" run --rm "$IMAGE" imapsync --version)"
echo "$version"
if [ -n "$EXPECTED_VERSION" ] && [ "$version" != "$EXPECTED_VERSION" ]; then
	fail "expected imapsync $EXPECTED_VERSION, got $version"
fi

echo "== refuses to start without configuration"
if "$ENGINE" run --rm "$IMAGE" >/dev/null 2>&1; then
	fail "container started without IMAPSYNC_* variables"
fi

echo "== start two IMAP servers"
"$ENGINE" network create "$ID" >/dev/null
for side in src dst; do
	"$ENGINE" run -d --name "$ID-$side" --network "$ID" -e USER_PASSWORD="$PASSWORD" "$DOVECOT_IMAGE" >/dev/null
done
sleep 3

seed() {
	printf 'From: test@example.com\r\nTo: user@example.com\r\nSubject: %s\r\nMessage-ID: <%s@example.com>\r\n\r\nhello\r\n' "$1" "$1" |
		"$ENGINE" exec -i "$ID-src" doveadm save -u user
}
count_dst() {
	"$ENGINE" exec "$ID-dst" doveadm search -u user mailbox INBOX subject "$1" 2>/dev/null | wc -l | tr -d ' '
}
wait_for() { # <subject> <seconds>
	for _ in $(seq "$2"); do
		[ "$(count_dst "$1")" -ge 1 ] && return 0
		sleep 1
	done
	return 1
}

seed first-message

echo "== manual sync"
# Dovecot uses a self-signed cert, so verification is off for the test only.
"$ENGINE" run -d --name "$ID-sync" --network "$ID" \
	-e IMAPSYNC_HOST1="$ID-src" -e IMAPSYNC_USER1=user -e IMAPSYNC_PASSWORD1="$PASSWORD" \
	-e IMAPSYNC_HOST2="$ID-dst" -e IMAPSYNC_USER2=user -e IMAPSYNC_PASSWORD2="$PASSWORD" \
	-e IMAPSYNC_TLS_ARGS="--ssl1 --ssl2 --sslargs1 SSL_verify_mode=0 --sslargs2 SSL_verify_mode=0" \
	-e IMAPSYNC_EXTRA_ARGS="--port1 31993 --port2 31993" \
	-e CRON_SCHEDULE="* * * * *" \
	"$IMAGE" >/dev/null
sleep 2
"$ENGINE" exec "$ID-sync" imapsync-job >/dev/null 2>&1 || { "$ENGINE" logs "$ID-sync"; fail "manual imapsync-job failed"; }
wait_for first-message 10 || fail "first message was not synced by imapsync-job"
echo "ok: first message synced"

echo "== sync from cron"
seed second-message
wait_for second-message 90 || { "$ENGINE" logs "$ID-sync"; fail "second message was not synced by cron"; }
echo "ok: second message synced"

logs="$("$ENGINE" logs "$ID-sync" 2>&1)"
grep -q "port \[31993\]" <<<"$logs" || fail "cron run did not connect via TLS port"
grep -q "Exiting with return value 0" <<<"$logs" || fail "no successful imapsync run in logs"
if grep -q "$PASSWORD" <<<"$logs"; then fail "password appears in logs"; fi

echo "PASS"
