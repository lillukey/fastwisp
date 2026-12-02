# Stage 1: Compile epoxy-server with Rust Nightly & release optimizations
FROM rustlang/rust:nightly-slim AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    git ca-certificates build-essential pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

RUN REPO="https://""github"".com/MercuryWorkshop/epoxy-tls.git" \
    && git clone --depth 1 "$REPO" /src
WORKDIR /src

# Use Cargo profile env vars (avoids -C embed-bitcode=no conflict on build scripts)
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

# Generate default config (or fall back to example config) and bind to Render's port 10000
RUN mkdir -p /etc/epoxy \
    && (epoxy-server --default-config > /etc/epoxy/config.toml 2>/dev/null || cp /opt/epoxy-server-src/*.toml /etc/epoxy/config.toml) \
    && sed -i 's/bind = .*/bind = ["tcp", "0.0.0.0:10000"]/' /etc/epoxy/config.toml \
    && rm -rf /opt/epoxy-server-src

EXPOSE 10000
CMD ["epoxy-server", "/etc/epoxy/config.toml"]
