# imapsync-cron

[imapsync](https://imapsync.lamiral.info/) once a day. Small Alpine image: imapsync and
its Perl modules are installed from Alpine's signed packages, nothing is fetched from elsewhere.

## Usage

Copy [.env.example](.env.example) to `.env`, fill it in, and run `docker compose up -d`
with [docker-compose.yml](docker-compose.yml).

Syncs when the container starts, then every `SYNC_INTERVAL` seconds counted from 00:00 UTC:
`86400` (default) at midnight UTC, `21600` at 00, 06, 12 and 18 UTC, `3600` on the hour.
To sync now, restart the container. A failed sync is logged and retried at the next run; the container keeps running.

**TLS:** both servers must offer IMAP over TLS on port 993 with a valid certificate.
Without `--ssl1/--ssl2` imapsync would quietly fall back to plaintext port 143 if 993 is
blocked. To change this, set `IMAPSYNC_TLS_ARGS` (default
`--ssl1 --ssl2 --sslargs1 SSL_verify_mode=1 --sslargs2 SSL_verify_mode=1`), e.g. `--tls2`
instead of `--ssl2` for a STARTTLS-only server.

## Updates

- Every Monday the image is rebuilt without cache, picking up Alpine security fixes and
  any newer imapsync package.
- Dependabot bumps the `FROM` line to each new Alpine release. The pull request runs an
  end-to-end test (a real sync between two Dovecot servers), is merged when it passes,
  and the image is published.

Images for amd64 and arm64. Tags: `latest`, the imapsync version (e.g. `2.314`), and `sha-<commit>`.

## Test locally

```bash
docker build -t imapsync-cron:dev .
IMAGE=imapsync-cron:dev test/test.sh   # add ENGINE=podman for podman
```
