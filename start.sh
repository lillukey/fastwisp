#!/bin/sh
set -eu

CONFIG_FILE="${WARP_CONFIG_FILE:-/etc/secrets/warp.json}"
PORT="${PORT:-10000}"
SOCKS_ADDR="127.0.0.1:40000"
REPORT_DIR="/tmp/warp-lab"
PUBLIC_DIR="$REPORT_DIR/public"
mkdir -p "$REPORT_DIR" "$PUBLIC_DIR"
SING_BOX_PID=""

WARP_STATUS="NOT RUN"
DDG_STATUS="NOT RUN"
GRAFTCP_STATUS="NOT RUN"
DETAIL=""

write_report() {
    cat > "$PUBLIC_DIR/index.html" <<HTML
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>FastWisp WARP Lab</title>
<style>
body{font:16px/1.55 system-ui,sans-serif;max-width:760px;margin:48px auto;padding:0 20px;background:#111318;color:#e8eaf0}
h1{font-size:26px}section{background:#1b1e25;border:1px solid #343946;border-radius:12px;padding:18px;margin:14px 0}
.status{font-weight:700}.detail{color:#b7bfce;font-size:14px}
</style>
</head>
<body>
<h1>FastWisp WARP experiment</h1>
<section><div>WARP / Cloudflare trace: <span class="status">$WARP_STATUS</span></div></section>
<section><div>DuckDuckGo HTML fetch: <span class="status">$DDG_STATUS</span></div></section>
<section><div>Graftcp ptrace + SOCKS + DNS test: <span class="status">$GRAFTCP_STATUS</span></div></section>
<section><div>Next action</div><p class="detail">$DETAIL</p></section>
<p class="detail">This is an isolated experiment. It does not modify or replace the FastWisp main deployment.</p>
</body></html>
HTML
}

serve_report() {
    if [ -n "${SING_BOX_PID:-}" ]; then
        kill "$SING_BOX_PID" 2>/dev/null || true
        wait "$SING_BOX_PID" 2>/dev/null || true
        SING_BOX_PID=""
    fi
    write_report
    echo "[WARP-LAB] Diagnostic report is being served on 0.0.0.0:$PORT"
    exec python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$PUBLIC_DIR"
}

if [ ! -r "$CONFIG_FILE" ]; then
    WARP_STATUS="NOT RUN — Secret File missing"
    GRAFTCP_STATUS="NOT RUN"
    DETAIL="Add a Render Secret File named warp.json. Render mounts it at /etc/secrets/warp.json. Do not commit WARP private keys or client identifiers to GitHub."
    echo "[WARP-LAB] Missing WARP config: $CONFIG_FILE"
    serve_report
fi

echo "[WARP-LAB] Validating sing-box configuration..."
if ! sing-box check -c "$CONFIG_FILE" >"$REPORT_DIR/config-check.log" 2>&1; then
    WARP_STATUS="FAILED — sing-box config check"
    GRAFTCP_STATUS="NOT RUN"
    DETAIL="The Secret File is present but sing-box rejected it. Check the Render logs for the config-check error. Confirm the WireGuard keys, address, endpoint IP, and three reserved bytes are valid."
    cat "$REPORT_DIR/config-check.log"
    serve_report
fi

echo "[WARP-LAB] Starting sing-box userspace WireGuard endpoint..."
sing-box run -c "$CONFIG_FILE" >"$REPORT_DIR/sing-box.log" 2>&1 &
SING_BOX_PID=$!

shutdown() {
    kill "$SING_BOX_PID" 2>/dev/null || true
}
trap shutdown EXIT INT TERM

TRACE_OK=0
attempt=1
while [ "$attempt" -le 30 ]; do
    if ! kill -0 "$SING_BOX_PID" 2>/dev/null; then
        echo "[WARP-LAB] sing-box exited during startup."
        cat "$REPORT_DIR/sing-box.log"
        break
    fi

    if curl --fail --silent --show-error --max-time 8 \
        --socks5-hostname "$SOCKS_ADDR" \
        https://cloudflare.com/cdn-cgi/trace \
        >"$REPORT_DIR/cloudflare-trace.txt" 2>"$REPORT_DIR/cloudflare-curl.err"; then
        if grep -q '^warp=on$' "$REPORT_DIR/cloudflare-trace.txt"; then
            TRACE_OK=1
            break
        fi
    fi

    sleep 2
    attempt=$((attempt + 1))
done

if [ "$TRACE_OK" -ne 1 ]; then
    WARP_STATUS="FAILED — no warp=on trace"
    GRAFTCP_STATUS="SKIPPED — WARP test did not pass"
    DETAIL="The SOCKS listener did not return a Cloudflare trace containing warp=on. Check /tmp is not available publicly; inspect Render logs for sing-box startup and connection errors. Confirm UDP egress, WARP reserved bytes, endpoint IP, and keys."
    echo "[WARP-LAB] WARP test failed; not launching Epoxy."
    cat "$REPORT_DIR/sing-box.log"
    serve_report
fi

WARP_STATUS="PASS — warp=on"
echo "[WARP-LAB] WARP egress verified (warp=on)."

if curl --fail --location --silent --show-error --max-time 30 \
    --socks5-hostname "$SOCKS_ADDR" \
    https://duckduckgo.com/ \
    -o "$REPORT_DIR/duckduckgo.html" 2>"$REPORT_DIR/duckduckgo-curl.err"; then
    DDG_BYTES=$(wc -c < "$REPORT_DIR/duckduckgo.html" | tr -d ' ')
    if [ "$DDG_BYTES" -gt 1000 ]; then
        DDG_STATUS="PASS — downloaded $DDG_BYTES bytes"
    else
        DDG_STATUS="FAILED — response unexpectedly small ($DDG_BYTES bytes)"
    fi
else
    DDG_STATUS="FAILED — curl could not fetch DuckDuckGo"
fi
echo "[WARP-LAB] DuckDuckGo test: $DDG_STATUS"

echo "[WARP-LAB] Testing Graftcp ptrace, TCP proxying, and DNS-over-TCP..."
set +e
timeout 40s graftcp \
    --socks5 "$SOCKS_ADDR" \
    --enable-dns \
    --dns-server 1.1.1.1:53 \
    --select_proxy_mode=only_socks5 \
    curl --fail --silent --show-error --max-time 25 \
    https://cloudflare.com/cdn-cgi/trace \
    >"$REPORT_DIR/graftcp-trace.txt" 2>"$REPORT_DIR/graftcp-test.log"
GRAFTCP_EXIT=$?
set -e

if [ "$GRAFTCP_EXIT" -eq 0 ] && grep -q '^warp=on

GRAFTCP_STATUS="FAILED — ptrace or proxied connection test (exit $GRAFTCP_EXIT)"
DETAIL="WARP works, but Graftcp did not complete a WARP-routed request. The service is not launching Epoxy without egress protection. Inspect the Render logs for the Graftcp error. If Render blocks ptrace, the next experiment is a small Epoxy TCP-connect patch using a SOCKS5 dialer."
echo "[WARP-LAB] Graftcp test failed with exit code $GRAFTCP_EXIT; Epoxy will not start unwrapped."
cat "$REPORT_DIR/graftcp-test.log" 2>/dev/null || true
serve_report
 "$REPORT_DIR/graftcp-trace.txt"; then
    echo "[WARP-LAB] Graftcp TCP and UDP-DNS bootstrap tests passed."
    echo "[WARP-LAB] Testing DNS-over-TCP through WARP..."
    set +e
    timeout 20s graftcp \
        --socks5 "$SOCKS_ADDR" \
        --select_proxy_mode=only_socks5 \
        python3 /usr/local/bin/test-dns-tcp.py
    DNS_TCP_EXIT=$?
    set -e

    if [ "$DNS_TCP_EXIT" -eq 0 ]; then
        GRAFTCP_STATUS="PASS — TCP egress and DNS-over-TCP"
        echo "[WARP-LAB] DNS-over-TCP test passed. Launching Epoxy."
        DETAIL="WARP egress and DNS-over-TCP are verified. Epoxy uses TCP DNS through Graftcp and the local WARP SOCKS5 endpoint."
        write_report
        sed -i "s/0.0.0.0:10000/0.0.0.0:$PORT/g" /etc/epoxy/config.toml
        exec graftcp \
            --socks5 "$SOCKS_ADDR" \
            --select_proxy_mode=only_socks5 \
            epoxy-server /etc/epoxy/config.toml
    fi

    GRAFTCP_STATUS="FAILED — DNS-over-TCP preflight (exit $DNS_TCP_EXIT)"
    DETAIL="WARP TCP egress worked, but the DNS-over-TCP preflight failed. Epoxy will not start until DNS-over-TCP through the local WARP SOCKS5 endpoint succeeds."
    echo "[WARP-LAB] DNS-over-TCP preflight failed (exit $DNS_TCP_EXIT); Epoxy will not start."
    serve_report
fi

GRAFTCP_STATUS="FAILED — ptrace or proxied connection test (exit $GRAFTCP_EXIT)"
DETAIL="WARP works, but Graftcp did not complete a WARP-routed request. The service is not launching Epoxy without egress protection. Inspect the Render logs for the Graftcp error. If Render blocks ptrace, the next experiment is a small Epoxy TCP-connect patch using a SOCKS5 dialer."
echo "[WARP-LAB] Graftcp test failed with exit code $GRAFTCP_EXIT; Epoxy will not start unwrapped."
cat "$REPORT_DIR/graftcp-test.log" 2>/dev/null || true
serve_report
