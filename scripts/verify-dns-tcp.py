#!/usr/bin/env python3
import socket
import struct
import sys

DNS_SERVER = ("1.1.1.1", 53)
QUERY = bytes.fromhex(
    "123401000001000000000000076578616d706c6503636f6d0000010001"
)


def recv_exact(sock: socket.socket, size: int) -> bytes:
    chunks = bytearray()
    while len(chunks) < size:
        part = sock.recv(size - len(chunks))
        if not part:
            raise ConnectionError("DNS TCP connection closed before full response")
        chunks.extend(part)
    return bytes(chunks)


try:
    with socket.create_connection(DNS_SERVER, timeout=8) as conn:
        conn.settimeout(8)
        conn.sendall(struct.pack("!H", len(QUERY)) + QUERY)
        response_size = struct.unpack("!H", recv_exact(conn, 2))[0]
        response = recv_exact(conn, response_size)

    if len(response) < 12:
        raise ValueError(f"DNS response too short: {len(response)} bytes")
    if response[:2] != QUERY[:2]:
        raise ValueError("DNS transaction ID does not match")
    flags = struct.unpack("!H", response[2:4])[0]
    answers = struct.unpack("!H", response[6:8])[0]
    if not (flags & 0x8000) or (flags & 0x000F) != 0 or answers == 0:
        raise ValueError(
            f"DNS response invalid: flags=0x{flags:04x}, answers={answers}"
        )

    print(f"[WARP-LAB] DNS-over-TCP test passed ({len(response)} response bytes).")
except Exception as exc:
    print(f"[WARP-LAB] DNS-over-TCP test failed: {exc}", file=sys.stderr)
    raise SystemExit(1)
