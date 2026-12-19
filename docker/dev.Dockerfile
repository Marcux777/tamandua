# Development environment: clang for Bend's native builds, the pinned Bend, and Python for tests and benchmarks only.
FROM ubuntu:24.04
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates clang curl git make python3 python3-venv time \
 && rm -rf /var/lib/apt/lists/*
ARG BEND_VERSION=2.0.40
ARG BEND_SHA256=c9ff8d67bd903fb6ad9a26b43d8a62c01021de82a44d55ce4a3dcd4732113d6b
RUN curl --proto '=https' --tlsv1.2 -fsSL -o /tmp/bend.tar.gz \
      "https://github.com/bendlang/bend/releases/download/v${BEND_VERSION}/bend-${BEND_VERSION}-linux-x64.tar.gz" \
 && echo "${BEND_SHA256}  /tmp/bend.tar.gz" | sha256sum -c - \
 && mkdir -p /opt/bend && tar -xzf /tmp/bend.tar.gz -C /opt/bend --strip-components=1 \
 && rm /tmp/bend.tar.gz
# only the comparisons with Polars use it
RUN python3 -m venv /opt/py && /opt/py/bin/pip install --no-cache-dir -q numpy==2.5.5 polars
USER ubuntu
ENV BEND_NO_TELEMETRY=1 PATH=/opt/bend/bin:/opt/py/bin:/usr/local/bin:/usr/bin:/bin
WORKDIR /work
CMD ["sleep", "infinity"]
