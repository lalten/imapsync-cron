# imapsync-cron

[imapsync](https://imapsync.lamiral.info/) on a cron schedule, in one container.
It is built on the official [`gilleslamiral/imapsync`](https://hub.docker.com/r/gilleslamiral/imapsync) image
(Debian, maintained by the imapsync author) and adds cron plus a small wrapper.

## Usage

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
      # optional:
      # CRON_SCHEDULE: "0 0 * * *"
      # TZ: Europe/Berlin
      # RUN_ON_START: "true"
```

| Variable | Default | Meaning |
| --- | --- | --- |
| `IMAPSYNC_HOST1/USER1/PASSWORD1` | required | Source account |
| `IMAPSYNC_HOST2/USER2/PASSWORD2` | required | Destination account |
| `CRON_SCHEDULE` | `0 0 * * *` | When to sync (cron syntax, in `TZ`) |
| `TZ` | UTC | Time zone for the schedule |
| `RUN_ON_START` | `false` | Also sync once right after the container starts |
| `IMAPSYNC_TLS_ARGS` | `--ssl1 --ssl2 --sslargs1 SSL_verify_mode=1 --sslargs2 SSL_verify_mode=1` | TLS options, see below |
| `IMAPSYNC_EXTRA_ARGS` | empty | More imapsync options, e.g. `--automap --exclude Junk` |

Run a single sync by hand with `docker exec <container> imapsync-job`.

### TLS

By default both sides must offer IMAP over TLS on port 993 with a valid certificate.
Without `--ssl1/--ssl2`, imapsync quietly falls back to plaintext on port 143 when port 993
does not answer, which would send the passwords in the clear. If a server only offers
STARTTLS on port 143, set for example
`IMAPSYNC_TLS_ARGS="--ssl1 --tls2 --sslargs1 SSL_verify_mode=1 --sslargs2 SSL_verify_mode=1"`.

### How it runs

- `cron` runs as root in the foreground (PID 1). The job hands imapsync its settings
  through a root-only file and runs imapsync itself as `nobody:nogroup`.
- Output goes to the container log. If a run is still going when the next one is due,
  the new one is skipped.

## Updates

- **imapsync releases / base image rebuilds**: Dependabot checks the `FROM` line every day.
  Its pull request is built and tested end to end (a real sync between two Dovecot servers).
  When the test passes, the pull request is merged and the image is published.
- **Debian security updates**: a scheduled build every Monday rebuilds without cache
  (`apt-get upgrade`) and publishes again.
- **GitHub Actions**: Dependabot, weekly, merged the same way.

Tags: `latest`, `<imapsync version>` (e.g. `2.326`), and `<version>-<YYYYMMDD>` to roll back to.

Images go to `ghcr.io/<owner>/imapsync-cron`. To also push to Docker Hub, set the repository
variable `DOCKERHUB_USERNAME` and the secret `DOCKERHUB_TOKEN` (a Docker Hub access token
with write access).

## Local development

```bash
docker build -t imapsync-cron:dev .
IMAGE=imapsync-cron:dev EXPECTED_VERSION=2.326 test/test.sh
```

With podman, add `ENGINE=podman` to the test command.
