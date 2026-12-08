FROM --platform=linux/arm64 debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    love \
    xvfb \
    xauth \
    imagemagick \
    alsa-utils \
    python3 \
    iproute2 \
    procps \
    ca-certificates \
  && rm -rf /var/lib/apt/lists/*

ENV DISPLAY=:99 \
    PORTABLE_SYSFS_ROOT=/tmp/portable-rg351p-sim \
    PORTABLE_FORCE_LINUX_PROBE=1 \
    PORTABLE_HW_REPORT=/tmp/portable-hw-report.json

WORKDIR /workspace
COPY entrypoint.sh /usr/local/bin/portable-sim-entrypoint
RUN chmod +x /usr/local/bin/portable-sim-entrypoint

ENTRYPOINT ["/usr/local/bin/portable-sim-entrypoint"]
CMD ["selftest"]
