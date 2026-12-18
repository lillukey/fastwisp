from pathlib import Path


def replace_once(path: str, old: str, new: str) -> None:
    file_path = Path(path)
    source = file_path.read_text()
    count = source.count(old)
    if count != 1:
        raise SystemExit(
            f"{path}: expected exactly one source anchor, found {count}; no edit made"
        )
    file_path.write_text(source.replace(old, new, 1))
    print(f"[WARP-LAB] Updated {path}")


replace_once(
    "/src/server/src/main.rs",
    """config::{NameServerConfigGroup, ResolverConfig},
\tname_server::TokioConnectionProvider,""",
    """config::{NameServerConfigGroup, ResolverConfig},
\tname_server::TokioConnectionProvider,
\tproto::xfer::Protocol,""",
)

replace_once(
    "/src/server/src/main.rs",
    "NameServerConfigGroup::from_ips_clear(&CONFIG.stream.dns_servers, 53, true),",
    """{
\t\t\t\t\tlet mut name_servers =
\t\t\t\t\t\tNameServerConfigGroup::from_ips_clear(&CONFIG.stream.dns_servers, 53, true);
\t\t\t\t\tname_servers.retain(|server| server.protocol == Protocol::Tcp);
\t\t\t\t\tinfo!("WARP-LAB resolver configured for TCP-only DNS");
\t\t\t\t\tname_servers
\t\t\t\t},""",
)

source = Path("/src/server/src/main.rs").read_text()
if "proto::xfer::Protocol" not in source:
    raise SystemExit("TCP DNS Protocol import missing")
if "name_servers.retain(|server| server.protocol == Protocol::Tcp);" not in source:
    raise SystemExit("TCP-only resolver configuration missing")

print("[WARP-LAB] Epoxy resolver now uses TCP-only DNS.")
