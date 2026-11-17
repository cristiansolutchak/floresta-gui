# syntax=docker/dockerfile:1.7
#
# Floresta Desktop for a home server (Umbrel and similar): the app's web
# build, served by its headless server, which runs florestad in the same
# container. One image per architecture (linux/amd64, linux/arm64):
#
#   docker buildx build --platform linux/amd64,linux/arm64 -t floresta-desktop .
#
# The web build and the server are compiled once, on the build machine; the
# server is cross-compiled for the target. florestad comes from the signed
# release repository, pinned by commit and by sha256.

ARG FLUTTER_IMAGE=ghcr.io/cirruslabs/flutter:3.35.5@sha256:b200d9ead8fc5c8aab2dfdad40f0f8acb86f67be4c840b6830182be83a03f810
ARG DEBIAN_IMAGE=debian:bookworm-slim@sha256:734a72b3d6142a71993b4bc580ca01d8ca687f77a2c422d96a961d3376b179bc

# ---------------------------------------------------------------- app
FROM --platform=$BUILDPLATFORM ${FLUTTER_IMAGE} AS app
ARG TARGETARCH
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get --enforce-lockfile
COPY analysis_options.yaml LICENSE-MIT LICENSE-APACHE ./
COPY assets assets
COPY web web
COPY lib lib
COPY bin bin
RUN flutter build web --release --no-web-resources-cdn \
 && case "$TARGETARCH" in \
      amd64) arch=x64 ;; \
      arm64) arch=arm64 ;; \
      *) echo "unsupported architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac \
 && mkdir -p /out \
 && dart compile exe bin/floresta_server.dart \
      --target-os linux --target-arch "$arch" -o /out/floresta-server \
 && cp -r build/web /out/web

# ---------------------------------------------------------------- florestad
FROM --platform=$BUILDPLATFORM ${DEBIAN_IMAGE} AS florestad
ARG TARGETARCH
# floresta-gui-release, "Publish florestad master 3a47993 with Swift Sync".
ARG RELEASE_COMMIT=e87ff73abd0c18f8f5998690dac350a5fa9726bb
ARG FLORESTAD=florestad-v0.9.0-master-3a479935
ARG FLORESTAD_SHA256_AMD64=79e871f04d726bf4fe4511cd9c36febbe09b8ae25959620bfe98774308bf1101
ARG FLORESTAD_SHA256_ARM64=d6bfb6b7387996fa4be37ac58aed302cacc0151ee15b595a3c09c72a52070336
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
RUN case "$TARGETARCH" in \
      amd64) arch=x64; sum="$FLORESTAD_SHA256_AMD64" ;; \
      arm64) arch=arm64; sum="$FLORESTAD_SHA256_ARM64" ;; \
      *) echo "unsupported architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac \
 && base="https://raw.githubusercontent.com/cristiansolutchak/floresta-gui-release/$RELEASE_COMMIT/florestad" \
 && curl -fsSL --proto '=https' --tlsv1.2 -o /florestad "$base/$FLORESTAD-linux-$arch" \
 && echo "$sum  /florestad" | sha256sum -c - \
 && chmod 0755 /florestad

# ---------------------------------------------------------------- runtime
FROM ${DEBIAN_IMAGE}
# ca-certificates: the server downloads the Swift Sync hints over https.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /data /usr/share/doc/floresta-desktop \
 && chown 1000:1000 /data
COPY --from=florestad /florestad /usr/local/bin/florestad
COPY --from=app /out/floresta-server /usr/local/bin/floresta-server
COPY --from=app /out/web /usr/share/floresta-desktop/web
COPY LICENSE-MIT LICENSE-APACHE /usr/share/doc/floresta-desktop/
COPY assets/licenses/floresta-LICENSE-MIT /usr/share/doc/floresta-desktop/florestad-LICENSE-MIT

ENV FLORESTAD_PATH=/usr/local/bin/florestad \
    FLORESTA_DATA=/data \
    FLORESTA_WEB_ROOT=/usr/share/floresta-desktop/web \
    FLORESTA_SERVER_BIND=0.0.0.0 \
    FLORESTA_SERVER_PORT=8080

# florestad's RPC and Electrum stay on the container's loopback; only the
# app's server is published.
USER 1000:1000
VOLUME /data
EXPOSE 8080
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/local/bin/floresta-server"]
