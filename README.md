# imapsync-cron

[imapsync](https://imapsync.lamiral.info/) on a cron schedule. Small Alpine image: imapsync and
its Perl modules are installed from Alpine's signed packages, nothing is fetched from elsewhere.

```yaml
services:
  imapsync:
    image: ghcr.io/lalten/imapsync-cron:latest
    restart: unless-stopped
    environment:
      IMAPSYNC_HOST1: imap.source.example
      IMAPSYNC_USER1: me@source.example
      IMAPSYNC_PASSWORD1: ...
      IMAPSYNC_HOST2: imap.dest.example
      IMAPSYNC_USER2: me@dest.example
      IMAPSYNC_PASSWORD2: ...
      # CRON_SCHEDULE: "0 0 * * *"   # default: daily at midnight
      # TZ: Europe/Berlin             # default: UTC
      # IMAPSYNC_EXTRA_ARGS: "--automap --exclude Junk"
```

Sync once by hand: `docker exec <container> imapsync-job`.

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

Tags: `latest` and the imapsync version, e.g. `2.314`.

## Test locally

```bash
docker build -t imapsync-cron:dev .
IMAGE=imapsync-cron:dev test/test.sh   # add ENGINE=podman for podman
```
