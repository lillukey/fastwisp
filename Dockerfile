# Stage 1: Compile epoxy-server with Rust Nightly & release optimizations
FROM rustlang/rust:nightly-slim AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    git ca-certificates pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

RUN REPO="https://""github"".com/MercuryWorkshop/epoxy-tls.git" \
    && git clone --depth 1 "$REPO" /src
WORKDIR /src

# Build with single codegen unit & LTO for maximum throughput and minimal binary size
RUN RUSTFLAGS="-C lto=fat -C codegen-units=1" \
    cargo build --release --bin epoxy-server \
    && strip target/release/epoxy-server

# Stage 2: Minimal Debian runtime (~25 MB total image footprint)
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /src/target/release/epoxy-server /usr/local/bin/epoxy-server

# Generate the exact default config and bind to Render's port 10000
RUN mkdir -p /etc/epoxy \
    && epoxy-server --default-config > /etc/epoxy/config.toml \
    && sed -i 's/bind = .*/bind = ["tcp", "0.0.0.0:10000"]/' /etc/epoxy/config.toml

EXPOSE 10000
CMD ["epoxy-server", "/etc/epoxy/config.toml"]
