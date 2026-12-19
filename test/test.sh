#!/usr/bin/env bash
# End-to-end test: sync between two throwaway Dovecot servers.
#   IMAGE=imapsync-cron:dev test/test.sh          (add ENGINE=podman for podman)
set -euo pipefail

ENGINE="${ENGINE:-docker}"
IMAGE="${IMAGE:?set IMAGE to the image under test}"
DOVECOT_IMAGE="docker.io/dovecot/dovecot:2.4.5"
PASSWORD="p'a\"ss w\$rd" # quotes, space and $ must survive the trip
ID="imapsync-test-$$"

fail() { echo "FAIL: $*" >&2; "$ENGINE" logs "$ID-sync" 2>&1 | tail -30 >&2 || true; exit 1; }
cleanup() { "$ENGINE" rm -f "$ID-sync" "$ID-bad" "$ID-src" "$ID-dst" >/dev/null 2>&1 || true; "$ENGINE" network rm "$ID" >/dev/null 2>&1 || true; }
trap cleanup EXIT

echo "== imapsync $("$ENGINE" run --rm "$IMAGE" imapsync --version)"

echo "== refuses to start without configuration, or with a bad SYNC_INTERVAL"
if "$ENGINE" run --rm "$IMAGE" >/dev/null 2>&1; then fail "started without IMAPSYNC_* variables"; fi
for v in IMAPSYNC_HOST1 IMAPSYNC_USER1 IMAPSYNC_PASSWORD1 IMAPSYNC_HOST2 IMAPSYNC_USER2 IMAPSYNC_PASSWORD2; do set -- "$@" -e "$v=x"; done
if "$ENGINE" run --rm "$@" -e SYNC_INTERVAL=1h "$IMAGE" >/dev/null 2>&1; then fail "started with SYNC_INTERVAL=1h"; fi

"$ENGINE" network create "$ID" >/dev/null
for side in src dst; do
	"$ENGINE" run -d --name "$ID-$side" --network "$ID" -e USER_PASSWORD="$PASSWORD" "$DOVECOT_IMAGE" >/dev/null
done

seed() {
	printf 'Subject: %s\r\nMessage-ID: <%s@example.com>\r\n\r\nhello\r\n' "$1" "$1" |
		"$ENGINE" exec -i "$ID-src" doveadm save -u user 2>/dev/null
}
wait_synced() {
	for _ in $(seq 60); do
		[ -n "$("$ENGINE" exec "$ID-dst" doveadm search -u user mailbox INBOX subject "$1" 2>/dev/null)" ] && return 0
		sleep 1
	done
	fail "$1 was not synced"
}
run() { # <name> <password1>
	# Dovecot has a self-signed cert, so verification is off for the test only.
	"$ENGINE" run -d --name "$1" --network "$ID" \
		-e IMAPSYNC_HOST1="$ID-src" -e IMAPSYNC_USER1=user -e IMAPSYNC_PASSWORD1="$2" \
		-e IMAPSYNC_HOST2="$ID-dst" -e IMAPSYNC_USER2=user -e IMAPSYNC_PASSWORD2="$PASSWORD" \
		-e IMAPSYNC_TLS_ARGS="--ssl1 --ssl2 --sslargs1 SSL_verify_mode=0 --sslargs2 SSL_verify_mode=0" \
		-e IMAPSYNC_EXTRA_ARGS="--port1 31993 --port2 31993" \
		-e SYNC_INTERVAL=5 \
		"$IMAGE" >/dev/null
}

echo "== syncs on start"
seed first
run "$ID-sync" "$PASSWORD"
wait_synced first

echo "== syncs again on schedule"
seed second
wait_synced second

logs="$("$ENGINE" logs "$ID-sync" 2>&1)"
grep -q "port \[31993\]" <<<"$logs" || fail "did not connect via the TLS port"
if grep -qF "$PASSWORD" <<<"$logs"; then fail "password appears in logs"; fi

echo "== keeps running after a failed login, hides the password, and stops promptly"
run "$ID-bad" "wrong-$PASSWORD"
for _ in $(seq 30); do grep -q "imapsync failed" <<<"$("$ENGINE" logs "$ID-bad" 2>&1)" && break; sleep 1; done
if grep -qF "wrong-$PASSWORD" <<<"$("$ENGINE" logs "$ID-bad" 2>&1)"; then fail "password appears in logs after a failed login"; fi
[ "$("$ENGINE" inspect -f '{{.State.Running}}' "$ID-bad")" = true ] || fail "container exited after a failed sync"
SECONDS=0
"$ENGINE" stop "$ID-bad" >/dev/null
[ "$SECONDS" -lt 5 ] || fail "stop took ${SECONDS}s"

echo "PASS"
