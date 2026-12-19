FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e

# imapsync and its Perl modules come as signed Alpine packages.
# upgrade: the weekly no-cache CI build picks up fixes released since the base image.
RUN apk upgrade --no-cache && apk add --no-cache imapsync

COPY --chmod=0755 imapsync-loop /usr/local/bin/

USER nobody
WORKDIR /tmp
ENV HOME=/tmp
CMD ["imapsync-loop"]
