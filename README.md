# FastWisp

FastWisp is a Wisp-compatible WebSocket relay. Its outbound TCP connections are routed through Cloudflare WARP using a userspace WireGuard tunnel provided by sing-box.

This repository's `main` branch is the production source for the Render service.

## Runtime architecture

1. **sing-box** starts a userspace WireGuard endpoint using the Render Secret File at `/etc/secrets/warp.json`. It exposes a SOCKS5 listener only on `127.0.0.1:40000`.
2. **Startup checks** verify that Cloudflare trace reports `warp=on` and that a real HTTPS fetch through the WARP SOCKS5 listener succeeds.
3. **Graftcp** is tested for TCP forwarding and DNS-over-TCP through the SOCKS5 listener.
4. **Epoxy** starts only after the WARP and Graftcp checks pass. Graftcp wraps Epoxy so its outbound TCP connections use the WARP route.
5. Epoxy listens on the Render service port (default `10000`) and handles the Wisp WebSocket protocol.

If a required startup check fails, the relay is not launched. The container instead serves a small diagnostic page on the service port and records the failure in the Render logs.

A normal browser visit to the service URL is not a complete connectivity test: FastWisp is a WebSocket relay, not a conventional website. Test it with a Wisp-compatible client.

## Render deployment

The production Render Web Service should build this repository's `main` branch using the root `Dockerfile`.

Under **Environment → Secret Files**, provide a file named `warp.json`. Render mounts it at:

```text
/etc/secrets/warp.json
```

Use [`warp-sing-box.example.json`](./warp-sing-box.example.json) as a structure template. Replace its placeholders with the values for your own WARP profile. **Never commit the completed secret file, private keys, or client identifiers to the repository.**

### Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `WARP_CONFIG_FILE` | `/etc/secrets/warp.json` | Path to the sing-box WARP configuration |
| `PORT` | `10000` | Port exposed by the Render service |

The SOCKS5 listener is intentionally loopback-only; it is an internal egress component and should not be exposed as a public service.

## Build components

- **Epoxy**: source revision `9cde724aea1a0f5e46b1c962b3d19ca1389af074` from the `multiplexed` branch.
- **Graftcp**: `v0.8.3`.
- **sing-box**: `v1.14.2`.

The Docker build applies the Epoxy diagnostic and TCP-only DNS patches before compiling the server. It also retains the destination restrictions that deny loopback, multicast, and non-global targets, plus the IPv6 link-local check.

## Repository layout

- `Dockerfile` — multi-stage build for Epoxy, Graftcp, sing-box, and the runtime image.
- `start.sh` — validates WARP egress, runs startup checks, and launches Epoxy.
- `scripts/patch-epoxy-diagnostics.py` — applies the diagnostic logging and timeout changes to the pinned Epoxy source.
- `scripts/patch-epoxy-tcp-dns.py` — configures Epoxy's resolver to use TCP DNS.
- `scripts/verify-dns-tcp.py` — startup preflight check for DNS-over-TCP connectivity.
- `warp-sing-box.example.json` — redacted configuration template; it contains no live credentials.

The Python utilities are build/runtime dependencies, not disposable experiments. Keep their paths in sync with the `COPY` instructions in the Dockerfile and the invocation in `start.sh`.
