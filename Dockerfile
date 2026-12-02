# Stage 1: Compile epoxy-server with Rust Nightly & release optimizations
FROM rustlang/rust:nightly-slim AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    git ca-certificates build-essential pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

RUN REPO="https://""github"".com/MercuryWorkshop/epoxy-tls.git" \
    && git clone --depth 1 "$REPO" /src
WORKDIR /src

# Epoxy's IPv6 global-address check currently leaves link-local detection commented out.
# Enable it so direct IPv6 URLs cannot target fe80::/10 destinations.
RUN sed -i 's@// || addr.is_unicast_link_local()@|| addr.is_unicast_link_local()@' /src/server/src/stream.rs \
    && grep -Fq '|| addr.is_unicast_link_local()' /src/server/src/stream.rs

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

# Generate the default config and bind the server to Render's interface.
# Security defaults: deny loopback, multicast, and all non-global destinations.
RUN mkdir -p /etc/epoxy \
    && (epoxy-server --default-config > /etc/epoxy/config.toml 2>/dev/null || cp /opt/epoxy-server-src/*.toml /etc/epoxy/config.toml) \
    && perl -0777 -i -pe 's/bind\s*=\s*\[[^\]]*\]/bind = ["tcp", "0.0.0.0:10000"]/s' /etc/epoxy/config.toml \
    && perl -i -pe 's/^([[:blank:]]*allow_loopback[[:blank:]]*=[[:blank:]]*)true[[:blank:]]*$/${1}false/; s/^([[:blank:]]*allow_multicast[[:blank:]]*=[[:blank:]]*)true[[:blank:]]*$/${1}false/; s/^([[:blank:]]*allow_non_global[[:blank:]]*=[[:blank:]]*)true[[:blank:]]*$/${1}false/' /etc/epoxy/config.toml \
    && grep -Eq '^allow_loopback[[:space:]]*=[[:space:]]*false$' /etc/epoxy/config.toml \
    && grep -Eq '^allow_multicast[[:space:]]*=[[:space:]]*false$' /etc/epoxy/config.toml \
    && grep -Eq '^allow_non_global[[:space:]]*=[[:space:]]*false$' /etc/epoxy/config.toml \
    && rm -rf /opt/epoxy-server-src

EXPOSE 10000
CMD ["epoxy-server", "/etc/epoxy/config.toml"]
