from pathlib import Path


def replace_once(path: str, old: str, new: str) -> None:
    file_path = Path(path)
    source = file_path.read_text()
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected one source anchor, found {count}; no edit made")
    file_path.write_text(source.replace(old, new, 1))
    print(f"[WARP-LAB] Applied focused Graftcp edit to {path}")


replace_once(
    "/graftcp/graftcp.c",
    """\tif (!write_loopback_token(pinfp->pid, addr, &dest, loopback_token,
\t\t\t\t  LOCAL_PROXY_PORT)) {""",
    """\tfprintf(stderr, "[GRAFTCP-TCP] rewrite family=%d destination=%s:%u token=%08x\\n",
\t\tdest.family, dest.ipstr, dest.port, loopback_token);
\tif (!write_loopback_token(pinfp->pid, addr, &dest, loopback_token,
\t\t\t\t  LOCAL_PROXY_PORT)) {""",
)

print("[WARP-LAB] TCP destination rewrite log installed.")
