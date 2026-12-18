# FastWisp WARP Lab (isolated branch)

This branch is an experiment only. It does not modify the `main` branch or the current FastWisp Render service.

## What it tests

1. **sing-box WARP userspace tunnel** — starts a WireGuard endpoint with `system: false`, a loopback-only SOCKS5 listener on `127.0.0.1:40000`, and DNS-over-TLS sent through the WARP endpoint.
2. **Real WARP egress** — requests `https://cloudflare.com/cdn-cgi/trace` through SOCKS and requires `warp=on`.
3. **DuckDuckGo** — downloads the DuckDuckGo homepage through SOCKS and checks that the response is non-trivial.
4. **Graftcp** — runs a separate curl process under Graftcp with SOCKS5 and DNS-over-TCP enabled. It requires that request to also return `warp=on`.
5. **Epoxy** — only if the Graftcp test passes, launches Epoxy under Graftcp. If Graftcp fails, Epoxy is deliberately NOT launched without egress protection; the service instead serves a diagnostic report.

The test uses the current FastWisp Epoxy security settings, including denying loopback, multicast, and non-global destinations, and the existing IPv6 link-local check.

## Create a separate Render service

Do not change the existing FastWisp service.

1. In Render, create a **new Web Service** from the existing repository `lillukey/fastwisp`.
2. Select branch **`warp-lab`**.
3. Choose Docker as the runtime and use the repository-root `Dockerfile`.
4. Keep the web service port at **10000** (Render's default).
5. Under **Environment → Secret Files**, add a file named **`warp.json`**. Render makes it available at `/etc/secrets/warp.json`.
6. Deploy the new service. Do not attach this branch to the current FastWisp service.

If the WARP config is missing or invalid, the container serves a diagnostic page instead of starting an unprotected Epoxy relay.

## Prepare the WARP Secret File

Start from `warp-sing-box.example.json` and replace every `REPLACE_...` value using your own WARP registration/profile:

- `address`: the IPv4 address CIDR from the WARP profile (and optionally its IPv6 CIDR).
- `private_key`: the WARP profile's private key.
- `public_key`: the WARP peer public key from the profile.
- `address` under `peers`: use a **numeric IP** for the WARP endpoint, not `engage.cloudflareclient.com`. This avoids needing a direct DNS lookup to bootstrap the tunnel.
- `reserved`: the three decimal bytes from your WARP registration's `config.client_id`. The standard `wgcf-profile.conf` normally omits this field. Decode the base64 `client_id` locally, for example:

```sh
python3 -c 'import base64; print(list(base64.b64decode("YOUR_CLIENT_ID")))'
```

Do not leave `reserved` as `[0, 0, 0]` unless those are actually the bytes for your registration. Do not use someone else's keys or client ID.

The template uses a Cloudflare DNS-over-TLS server and explicitly sets its detour to the WARP endpoint. The SOCKS inbound is bound only to loopback, not exposed publicly.

**Never commit the completed WARP config to GitHub or paste its private key here.** Upload it directly as the Render Secret File.

## How to read the results

Open the new Render service URL:

- If WARP and DuckDuckGo pass but Graftcp fails, the page will show the Graftcp failure and the Render logs should include its stderr. The Wisp server will not start unwrapped. The next step would be the small Epoxy TCP dialer patch discussed separately.
- If both WARP and Graftcp pass, the container starts Epoxy under Graftcp. The Render service will then respond as a Wisp server, and the WARP + Graftcp test results will be in the Render logs.
- If the WARP trace does not return `warp=on`, inspect sing-box logs first. Common causes include incorrect reserved bytes, peer address/key, or unavailable outbound UDP from the Render service.

For the SOCKS tests the script uses `curl --socks5-hostname`, not `--socks5`, so hostname resolution is sent to the SOCKS server rather than performed by curl locally.

## Versions and scope

- sing-box: `v1.14.2` (WireGuard endpoint format, including `system: false` and peer `reserved` bytes).
- Graftcp: `v0.8.3`.
- Epoxy source: pinned to `9cde724aea1a0f5e46b1c962b3d19ca1389af074`.
- The experiment is not a guarantee that Render permits WireGuard UDP or `ptrace`; the point of the separate service is to measure those two requirements without affecting FastWisp main.
