# Isolated WARP + Graftcp experiment.
# Deploy this branch as a NEW Render service. Do not deploy this branch over FastWisp main.

FROM rustlang/rust:nightly-slim AS epoxy-builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    git ca-certificates build-essential pkg-config libssl-dev python3 \
    && rm -rf /var/lib/apt/lists/*

# Pin Epoxy to the source revision currently used for this experiment.
RUN git clone --depth 1 --branch multiplexed https://github.com/MercuryWorkshop/epoxy-tls.git /src \
    && test "$(git -C /src rev-parse HEAD)" = "9cde724aea1a0f5e46b1c962b3d19ca1389af074"

WORKDIR /src

# Add temporary stream diagnostics so failed Wisp egress attempts are visible in Render logs.
COPY apply-warp-diagnostics.py /tmp/apply-warp-diagnostics.py
RUN python3 /tmp/apply-warp-diagnostics.py

# Preserve FastWisp's IPv6 link-local destination filtering.
RUN sed -i 's@// || addr.is_unicast_link_local()@|| addr.is_unicast_link_local()@' /src/server/src/stream.rs \
    && grep -Fq '|| addr.is_unicast_link_local()' /src/server/src/stream.rs

ENV CARGO_PROFILE_RELEASE_LTO=thin
ENV CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1

RUN cargo build --release --bin epoxy-server \
    && strip target/release/epoxy-server

FROM golang:1.25-bookworm AS graftcp-builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential ca-certificates git make python3 \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch v0.8.3 https://github.com/hmgle/graftcp.git /graftcp

COPY apply-graftcp-dns-diagnostics.py /tmp/apply-graftcp-dns-diagnostics.py
COPY apply-graftcp-packet-diagnostics.py /tmp/apply-graftcp-packet-diagnostics.py
RUN python3 /tmp/apply-graftcp-dns-diagnostics.py \
    && python3 /tmp/apply-graftcp-packet-diagnostics.py \
    && make -C /graftcp

FROM ghcr.io/sagernet/sing-box:v1.14.2 AS singbox

FROM debian:bookworm-slim AS runtime

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl perl python3 coreutils \
    && rm -rf /var/lib/apt/lists/*

COPY --from=epoxy-builder /src/target/release/epoxy-server /usr/local/bin/epoxy-server
COPY --from=graftcp-builder /graftcp/local/graftcp /usr/local/bin/graftcp
COPY --from=singbox /usr/local/bin/sing-box /usr/local/bin/sing-box

COPY start.sh /usr/local/bin/start.sh
RUN chmod 0755 /usr/local/bin/start.sh

# Generate Epoxy's normal config and retain FastWisp's outbound destination restrictions.
RUN mkdir -p /etc/epoxy \
    && epoxy-server --default-config > /etc/epoxy/config.toml \
    && perl -0777 -i -pe 's/bind\s*=\s*\[[^\]]*\]/bind = ["tcp", "0.0.0.0:10000"]/s' /etc/epoxy/config.toml \
    && sed -i -E 's/^(allow_loopback|allow_multicast|allow_non_global)([[:space:]]*=[[:space:]]*)true$/\1\2false/' /etc/epoxy/config.toml \
    && grep -Eq '^allow_loopback[[:space:]]*=[[:space:]]*false$' /etc/epoxy/config.toml \
    && grep -Eq '^allow_multicast[[:space:]]*=[[:space:]]*false$' /etc/epoxy/config.toml \
    && grep -Eq '^allow_non_global[[:space:]]*=[[:space:]]*false$' /etc/epoxy/config.toml \
    && sed -i -E 's/^dns_servers[[:space:]]*=[[:space:]]*\[\][[:space:]]*$/dns_servers = ["1.1.1.1"]/' /etc/epoxy/config.toml \
    && grep -Fq 'dns_servers = ["1.1.1.1"]' /etc/epoxy/config.toml \
    && test "$(grep -cE '^dns_servers[[:space:]]*=' /etc/epoxy/config.toml)" -eq 1

EXPOSE 10000
ENV WARP_CONFIG_FILE=/etc/secrets/warp.json
CMD ["/usr/local/bin/start.sh"]
