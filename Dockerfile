# VaelShell (`vsh`) on Alpine — multi-arch, static musl binary.
#
# The image carries a *prebuilt* static musl `vsh` (no compiler in the
# image). Build the binary for the target arch first, stage it as ./vsh
# in the build context, then build:
#
#   ./eng/build-target.sh linux-amd64-musl vaelshell.cli.main /tmp/vsh-musl
#   cp /tmp/vsh-musl ./vsh
#   docker build --platform linux/amd64 -t vsh .
#   docker run --rm vsh --version
#
#   # arm64:
#   ./eng/build-target.sh linux-arm64-musl vaelshell.cli.main /tmp/vsh-musl-arm64
#   cp /tmp/vsh-musl-arm64 ./vsh
#   docker build --platform linux/arm64 -t vsh .
FROM alpine:3.21

# TARGETARCH=amd64|arm64 (automatic with --platform) selects which
# prebuilt musl binary was staged as ./vsh in the build context.
ARG TARGETARCH
LABEL org.opencontainers.image.arch=$TARGETARCH \
      org.opencontainers.image.title="VaelShell (vsh)" \
      org.opencontainers.image.description="VaelShell static musl binary on Alpine"

COPY --chmod=0755 vsh /usr/local/bin/vsh

ENTRYPOINT ["/usr/local/bin/vsh"]
