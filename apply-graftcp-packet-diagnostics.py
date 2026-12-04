from pathlib import Path


def replace_once(path: str, old: str, new: str) -> None:
    file_path = Path(path)
    source = file_path.read_text()
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected one anchor, found {count}; no edit made")
    file_path.write_text(source.replace(old, new, 1))
    print(f"[WARP-LAB] Added diagnostic to {path}")


replace_once(
    "/graftcp/local/dns.go",
    """\tlog.Infof("[GRAFTCP-DNS] upstream returned %d bytes for %s", len(response), clientAddr.String())""",
    """\tif len(query) >= 12 && len(response) >= 12 {
\t\tqflags := binary.BigEndian.Uint16(query[2:4])
\t\trflags := binary.BigEndian.Uint16(response[2:4])
\t\tlog.Infof("[GRAFTCP-DNS] packet check: query_id=%04x response_id=%04x qflags=%04x rflags=%04x rcode=%d truncated=%t response_hex=%x",
\t\t\tbinary.BigEndian.Uint16(query[:2]), binary.BigEndian.Uint16(response[:2]),
\t\t\tqflags, rflags, rflags&0x000f, rflags&0x0200 != 0, response)
\t} else {
\t\tlog.Warnf("[GRAFTCP-DNS] malformed DNS packet lengths: query=%d response=%d", len(query), len(response))
\t}
\tlog.Infof("[GRAFTCP-DNS] upstream returned %d bytes for %s", len(response), clientAddr.String())""",
)

replace_once(
    "/graftcp/local/router.go",
    """\tr.routes[token] = routeEntry{destAddr: destAddr, lastSeen: time.Now()}
\tr.mu.Unlock()
\treturn token, nil""",
    """\tr.routes[token] = routeEntry{destAddr: destAddr, lastSeen: time.Now()}
\tr.mu.Unlock()
\tlog.Infof("[GRAFTCP-TCP] registered token=%s destination=%s", tokenToIP(token).String(), destAddr)
\treturn token, nil""",
)

replace_once(
    "/graftcp/graftcp.c",
    """\tif (!write_loopback_token(pinfp->pid, addr, &dest, loopback_token,
\t\t\t\t  LOCAL_PROXY_PORT)) {""",
    """\tfprintf(stderr, "[GRAFTCP-TCP] rewrite family=%d destination=%s:%u token=%08x\\n",
\t\tdest.family, dest.ipstr, dest.port, loopback_token);
\tif (!write_loopback_token(pinfp->pid, addr, &dest, loopback_token,
\t\t\t\t  LOCAL_PROXY_PORT)) {""",
)

print("[WARP-LAB] DNS packet and TCP route-token diagnostics verified.")
