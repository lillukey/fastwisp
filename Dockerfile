# Stage 1: Compile epoxy-server with Rust Nightly & release optimizations
FROM rustlang/rust:nightly-slim AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    git ca-certificates build-essential pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

RUN REPO="https://""github"".com/MercuryWorkshop/epoxy-tls.git" \
    && git clone --depth 1 "$REPO" /src
WORKDIR /src

ENV CARGO_PROFILE_RELEASE_LTO=thin
ENV CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1

RUN cargo build --release --bin epoxy-server \
    && strip target/release/epoxy-server

# Stage 2: Minimal Debian runtime
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /src/target/release/epoxy-server /usr/local/bin/epoxy-server
COPY --from=builder /src/server/ /opt/epoxy-server-src/

# Generate default config and cleanly replace multi-line bind array with 0.0.0.0:10000
RUN mkdir -p /etc/epoxy \
    && (epoxy-server --default-config > /etc/epoxy/config.toml 2>/dev/null || cp /opt/epoxy-server-src/*.toml /etc/epoxy/config.toml) \
    && perl -0777 -i -pe 's/bind\s*=\s*\[[^\]]*\]/bind = ["tcp", "0.0.0.0:10000"]/s' /etc/epoxy/config.toml \
    # Block loopback, multicast, and all non-globally-routable destinations. \
    && perl -i -pe 's/^(\s*allow_loopback\s*=\s*)true\s*$/$1false/; s/^(\s*allow_multicast\s*=\s*)true\s*$/$1false/; s/^(\s*allow_non_global\s*=\s*)true\s*$/$1false/' /etc/epoxy/config.toml \
    # Fail the image build if the generated config did not contain the expected protections. \
    && grep -Eq '^allow_loopback[[:space:]]*=[[:space:]]*false

EXPOSE 10000
CMD ["epoxy-server", "/etc/epoxy/config.toml"]
 /etc/epoxy/config.toml \
    && grep -Eq '^allow_multicast[[:space:]]*=[[:space:]]*false

EXPOSE 10000
CMD ["epoxy-server", "/etc/epoxy/config.toml"]
 /etc/epoxy/config.toml \
    && grep -Eq '^allow_non_global[[:space:]]*=[[:space:]]*false

EXPOSE 10000
CMD ["epoxy-server", "/etc/epoxy/config.toml"]
 /etc/epoxy/config.toml \
    && rm -rf /opt/epoxy-server-src

EXPOSE 10000
CMD ["epoxy-server", "/etc/epoxy/config.toml"]
