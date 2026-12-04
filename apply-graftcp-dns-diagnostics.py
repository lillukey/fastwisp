from pathlib import Path


def replace_once(path: str, old: str, new: str) -> None:
    file_path = Path(path)
    source = file_path.read_text()
    count = source.count(old)
    if count != 1:
        raise SystemExit(
            f"{path}: expected exactly one source match, found {count}; no partial edit"
        )
    file_path.write_text(source.replace(old, new, 1))
    print(f"[WARP-LAB] Instrumented {path}")


replace_once(
    "/graftcp/graftcp.c",
    """\tif (DNS_PROXY_PORT != 0 && dest.port == 53) {
\t\tbool ok;""",
    """\tif (DNS_PROXY_PORT != 0 && dest.port == 53) {
\t\tfprintf(stderr,
\t\t\t"[GRAFTCP-DNS] rewriting UDP %s:%u to 127.0.0.1:%u\\\\n",
\t\t\tdest.ipstr, dest.port, DNS_PROXY_PORT);
\t\tbool ok;""",
)

replace_once(
    "/graftcp/local/dns.go",
    """\t\tquery := make([]byte, n)
\t\tcopy(query, buf[:n])""",
    """\t\tquery := make([]byte, n)
\t\tcopy(query, buf[:n])
\t\tlog.Infof("[GRAFTCP-DNS] received UDP query from %s (%d bytes)", addr.String(), n)""",
)

replace_once(
    "/graftcp/local/dns.go",
    """\tresponse, err := p.exchangeTCP(query)
\tif err != nil {
\t\tlog.Errorf("DNS exchange for %s err: %s", clientAddr.String(), err.Error())
\t\treturn
\t}
\tif _, err := udpConn.WriteToUDP(response, clientAddr); err != nil {
\t\tlog.Errorf("DNS udp write to %s err: %s", clientAddr.String(), err.Error())
\t}""",
    """\tresponse, err := p.exchangeTCP(query)
\tif err != nil {
\t\tlog.Errorf("[GRAFTCP-DNS] upstream TCP exchange for %s failed: %s", clientAddr.String(), err.Error())
\t\treturn
\t}
\tlog.Infof("[GRAFTCP-DNS] upstream returned %d bytes for %s", len(response), clientAddr.String())
\tif _, err := udpConn.WriteToUDP(response, clientAddr); err != nil {
\t\tlog.Errorf("[GRAFTCP-DNS] UDP response to %s failed: %s", clientAddr.String(), err.Error())
\t\treturn
\t}
\tlog.Infof("[GRAFTCP-DNS] UDP response delivered to %s", clientAddr.String())""",
)

for path, needle in [
    ("/graftcp/graftcp.c", "[GRAFTCP-DNS] rewriting UDP"),
    ("/graftcp/local/dns.go", "[GRAFTCP-DNS] received UDP query"),
    ("/graftcp/local/dns.go", "[GRAFTCP-DNS] upstream returned"),
]:
    if needle not in Path(path).read_text():
        raise SystemExit(f"{path}: verification failed for {needle!r}")

print("[WARP-LAB] Graftcp DNS instrumentation verified.")
