# syntax=docker/dockerfile:1.7
#
# Floresta for a home server (Umbrel and similar): the app's web
# build, served by its headless server, which runs florestad in the same
# container. One image per architecture (linux/amd64, linux/arm64):
#
#   docker buildx build --platform linux/amd64,linux/arm64 -t floresta-gui .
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
# floresta-gui-release, "Publish florestad v0.10.0 for macOS, Linux and
# Windows in a new channel": the rpc-cookie channel (ADR-0014), whose
# florestad needs the RPC cookie the server sends.
ARG RELEASE_COMMIT=aa55ebf656ead8e4392f30eb3c83b64ff915fdd2
ARG FLORESTAD=florestad-v0.10.0
ARG FLORESTAD_SHA256_AMD64=27dd7092a5ec67875f75c47caa4786499bbb560ed0e469f6a097200f769f9092
ARG FLORESTAD_SHA256_ARM64=2a5ca42f0f364f1d8d8fcb550295f45a48937cc15b1872dfa04bb207335f3cff
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
RUN case "$TARGETARCH" in \
      amd64) arch=x64; sum="$FLORESTAD_SHA256_AMD64" ;; \
      arm64) arch=arm64; sum="$FLORESTAD_SHA256_ARM64" ;; \
      *) echo "unsupported architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac \
 && base="https://raw.githubusercontent.com/cristiansolutchak/floresta-gui-release/$RELEASE_COMMIT/florestad/rpc-cookie" \
 && curl -fsSL --proto '=https' --tlsv1.2 -o /florestad "$base/$FLORESTAD-linux-$arch" \
 && echo "$sum  /florestad" | sha256sum -c - \
 && chmod 0755 /florestad

# ---------------------------------------------------------------- runtime
FROM ${DEBIAN_IMAGE}
# ca-certificates: the server downloads the Swift Sync hints over https.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /data /usr/share/doc/floresta-gui \
 && chown 1000:1000 /data
COPY --from=florestad /florestad /usr/local/bin/florestad
COPY --from=app /out/floresta-server /usr/local/bin/floresta-server
COPY --from=app /out/web /usr/share/floresta-gui/web
COPY LICENSE-MIT LICENSE-APACHE /usr/share/doc/floresta-gui/
COPY assets/licenses/floresta-LICENSE-MIT /usr/share/doc/floresta-gui/florestad-LICENSE-MIT

ENV FLORESTAD_PATH=/usr/local/bin/florestad \
    FLORESTA_DATA=/data \
    FLORESTA_WEB_ROOT=/usr/share/floresta-gui/web \
    FLORESTA_SERVER_BIND=0.0.0.0 \
    FLORESTA_SERVER_PORT=8080

# florestad's RPC and Electrum stay on the container's loopback; only the
# app's server is published.
USER 1000:1000
VOLUME /data
EXPOSE 8080
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/local/bin/floresta-server"]
