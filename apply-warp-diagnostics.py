from pathlib import Path

def replace_once(path: str, old: str, new: str) -> None:
    file_path = Path(path)
    source = file_path.read_text()
    count = source.count(old)
    if count != 1:
        raise SystemExit(
            f"{path}: expected exactly one matching source block, found {count}; "
            "the pinned Epoxy source may have changed"
        )
    file_path.write_text(source.replace(old, new, 1))
    print(f"[WARP-LAB] Applied diagnostic edit to {path}")


replace_once(
    "/src/server/src/stream.rs",
    """\tstr::FromStr,
};""",
    """\tstr::FromStr,
\ttime::Duration,
};""",
)
replace_once(
    "/src/server/src/stream.rs",
    "use log::debug;",
    "use log::{debug, info};",
)

replace_once(
    "/src/server/src/main.rs",
    "config::{NameServerConfigGroup, ResolverConfig},",
    "config::{NameServerConfigGroup, ResolverConfig},\\n\\tproto::xfer::Protocol,",
)
replace_once(
    "/src/server/src/main.rs",
    "NameServerConfigGroup::from_ips_clear(&CONFIG.stream.dns_servers, 53, true),",
    """{
\\t\\t\\t\\t\\tlet mut name_servers =
\\t\\t\\t\\t\\t\\tNameServerConfigGroup::from_ips_clear(&CONFIG.stream.dns_servers, 53, true);
\\t\\t\\t\\t\\tname_servers.retain(|server| server.protocol == Protocol::Tcp);
\\t\\t\\t\\t\\tinfo!("WARP-LAB resolver configured for TCP-only DNS");
\\t\\t\\t\\t\\tname_servers
\\t\\t\\t\\t} ,""",
)
replace_once(
    "/src/server/src/stream.rs",
    """\t\tlet packet = RESOLVER
\t\t\t.resolve(packet.host)
\t\t\t.await
\t\t\t.context("failed to resolve hostname")?
\t\t\t.filter(|x| CONFIG.server.resolve_ipv6 || x.is_ipv4())""",
    """\t\tinfo!("Wisp DNS lookup started for {}", packet.host);
\t\tlet addresses = tokio::time::timeout(
\t\t\tDuration::from_secs(12),
\t\t\tRESOLVER.resolve(packet.host.clone()),
\t\t)
\t\t.await
\t\t.with_context(|| format!("DNS lookup timed out for {}", packet.host))?
\t\t.context("failed to resolve hostname")?;
\t\tinfo!("Wisp DNS lookup completed for {}", packet.host);

\t\tlet packet = addresses
\t\t\t.filter(|x| CONFIG.server.resolve_ipv6 || x.is_ipv4())""",
)
replace_once(
    "/src/server/src/stream.rs",
    """\t\t\t\tlet stream = TcpStream::connect(SocketAddr::new(ipaddr, packet.port))
\t\t\t\t\t.await
\t\t\t\t\t.with_context(|| format!("failed to connect to host {}", packet.host))?;""",
    """\t\t\t\tlet socket_addr = SocketAddr::new(ipaddr, packet.port);
\t\t\t\tinfo!("Wisp TCP connect started for {socket_addr}");
\t\t\t\tlet stream = tokio::time::timeout(
\t\t\t\t\tDuration::from_secs(15),
\t\t\t\t\tTcpStream::connect(socket_addr),
\t\t\t\t)
\t\t\t\t.await
\t\t\t\t.with_context(|| format!("TCP connect timed out for {socket_addr}"))?
\t\t\t\t.with_context(|| format!("failed to connect to host {}", packet.host))?;
\t\t\t\tinfo!("Wisp TCP connect completed for {socket_addr}");""",
)

replace_once(
    "/src/server/src/handle/wisp/mod.rs",
    "use log::{debug, trace};",
    "use log::{debug, info, trace, warn};",
)
replace_once(
    "/src/server/src/handle/wisp/mod.rs",
    """\tlet Ok(resolved) = ClientStream::resolve(connect).await else {
\t\tlet _ = muxstream.close(CloseReason::ServerStreamUnreachable).await;
\t\treturn None;
\t};""",
    """\tlet resolved = match ClientStream::resolve(connect).await {
\t\tOk(resolved) => resolved,
\t\tErr(error) => {
\t\t\twarn!("Wisp DNS resolution failed for {requested_stream:?}: {error:#}");
\t\t\tlet _ = muxstream.close(CloseReason::ServerStreamUnreachable).await;
\t\t\treturn None;
\t\t}
\t};""",
)
replace_once(
    "/src/server/src/handle/wisp/mod.rs",
    """\t\t\tlet Ok(stream) = ClientStream::connect(connect).await else {
\t\t\t\tlet _ = muxstream.close(CloseReason::ServerStreamUnreachable).await;
\t\t\t\treturn None;
\t\t\t};""",
    """\t\t\tlet stream = match ClientStream::connect(connect).await {
\t\t\t\tOk(stream) => stream,
\t\t\t\tErr(error) => {
\t\t\t\t\twarn!("Wisp outbound TCP connection failed for {resolved:?}: {error:#}");
\t\t\t\t\tlet _ = muxstream.close(CloseReason::ServerStreamUnreachable).await;
\t\t\t\t\treturn None;
\t\t\t\t}
\t\t\t};""",
)
replace_once(
    "/src/server/src/handle/wisp/mod.rs",
    """\t\tResolvedPacket::NoResolvedAddrs => {
\t\t\tlet _ = muxstream.close(CloseReason::ServerStreamUnreachable).await;""",
    """\t\tResolvedPacket::NoResolvedAddrs => {
\t\t\twarn!("Wisp DNS returned no permitted addresses for {requested_stream:?}");
\t\t\tlet _ = muxstream.close(CloseReason::ServerStreamUnreachable).await;""",
)
replace_once(
    "/src/server/src/handle/wisp/mod.rs",
    """\t\tResolvedPacket::Blocked => {
\t\t\tlet _ = muxstream""",
    """\t\tResolvedPacket::Blocked => {
\t\t\twarn!("Wisp blocked destination {requested_stream:?} by address policy");
\t\t\tlet _ = muxstream""",
)
def replace_in_section(
    path: str, section_start: str, section_end: str, old: str, new: str
) -> None:
    file_path = Path(path)
    source = file_path.read_text()
    start = source.find(section_start)
    end = source.find(section_end, start + len(section_start))
    if start < 0 or end < 0:
        raise SystemExit(f"{path}: could not locate section boundaries")
    section = source[start:end]
    count = section.count(old)
    if count != 1:
        raise SystemExit(
            f"{path}: expected exactly one match in selected section, found {count}"
        )
    section = section.replace(old, new, 1)
    file_path.write_text(source[:start] + section + source[end:])
    print(f"[WARP-LAB] Applied diagnostic edit to {path}")


replace_in_section(
    "/src/server/src/handle/wisp/mod.rs",
    "ClientStream::Tcp(stream) => {",
    "ClientStream::Udp(stream) => {",
    """\t\t\t\tErr(_) => {
\t\t\t\t\tlet _ = closer.close(CloseReason::Unexpected).await;""",
    """\t\t\t\tErr(error) => {
\t\t\t\t\twarn!("Wisp TCP forwarding failed for {resolved_stream:?}: {error:#}");
\t\t\t\t\tlet _ = closer.close(CloseReason::Unexpected).await;""",
)
replace_once(
    "/src/server/src/handle/wisp/mod.rs",
    """\tdebug!("[{id}] [{uuid}] stream requested: {connect:?}");""",
    """\tinfo!("[{id}] [{uuid}] Wisp stream requested: {connect:?}");""",
)
replace_once(
    "/src/server/src/handle/wisp/mod.rs",
    """\tdebug!("[{id}] [{uuid}] stream resolved and connected: {resolved_stream:?}");""",
    """\tinfo!("[{id}] [{uuid}] Wisp stream connected: {resolved_stream:?}");""",
)

# Guard the build against silently shipping a partially instrumented binary.
for path, needle in [
    ("/src/server/src/main.rs", "name_servers.retain(|server| server.protocol == Protocol::Tcp);"),
    ("/src/server/src/main.rs", "WARP-LAB resolver configured for TCP-only DNS"),
    ("/src/server/src/stream.rs", "Wisp DNS lookup started for"),
    ("/src/server/src/stream.rs", "Wisp TCP connect started for"),
    ("/src/server/src/handle/wisp/mod.rs", "Wisp DNS resolution failed for"),
    ("/src/server/src/handle/wisp/mod.rs", "Wisp outbound TCP connection failed for"),
]:
    if needle not in Path(path).read_text():
        raise SystemExit(f"{path}: diagnostic verification failed for {needle!r}")

print("[WARP-LAB] All Epoxy diagnostic edits verified.")
