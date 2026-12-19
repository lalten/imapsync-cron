# syntax=docker/dockerfile:1

# Official image by the imapsync author. Dependabot bumps tag + digest.
FROM gilleslamiral/imapsync:2.326@sha256:ece980cb0fd2806369975d2989a3e8d9fbf28d632cdd45a05961a1e511612ed5

USER root

# Pull in Debian security fixes released since the base image was built
# (the weekly scheduled CI build rebuilds without cache), then add cron.
RUN set -eux; \
    export DEBIAN_FRONTEND=noninteractive; \
    apt-get update; \
    apt-get -y upgrade; \
    apt-get -y install --no-install-recommends cron tzdata util-linux; \
    rm -rf /var/lib/apt/lists/* /etc/cron.d/* /etc/cron.daily/* /etc/cron.hourly/* \
           /etc/cron.monthly/* /etc/cron.weekly/* /etc/cron.yearly/*

COPY --chmod=0755 rootfs/usr/local/bin/ /usr/local/bin/

ENV CRON_SCHEDULE="0 0 * * *" \
    RUN_ON_START="false"

# cron itself needs root; the sync job drops to nobody:nogroup.
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["cron", "-f", "-L", "2"]
