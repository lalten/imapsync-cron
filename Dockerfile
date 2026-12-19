FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e

# imapsync and all its Perl modules come as signed Alpine packages.
# upgrade: the weekly no-cache CI build picks up fixes released since the base image.
RUN apk upgrade --no-cache && apk add --no-cache imapsync flock setpriv tzdata

COPY --chmod=0755 rootfs/usr/local/bin/ /usr/local/bin/

ENV CRON_SCHEDULE="0 0 * * *"

# crond needs root; the sync job drops to nobody:nogroup.
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["crond", "-f"]
