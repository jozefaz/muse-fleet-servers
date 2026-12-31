#!/usr/bin/env python3
"""Minimal TFTP GET (RFC 1350, octet, 512-byte blocks).
Usage: tftpget.py <host> <remotefile> <localfile>"""
import socket
import struct
import sys

host, remote, local = sys.argv[1], sys.argv[2], sys.argv[3]
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.settimeout(10)
rrq = struct.pack(">H", 1) + remote.encode() + b"\x00octet\x00"
s.sendto(rrq, (host, 69))
out = open(local, "wb")
expected = 1
while True:
    data, addr = s.recvfrom(516)
    op, block = struct.unpack(">HH", data[:4])
    if op == 5:
        sys.exit(f"TFTP error: {data[4:].decode('ascii', 'replace')}")
    if op != 3 or block != expected:
        sys.exit(f"unexpected packet op={op} block={block} want={expected}")
    out.write(data[4:])
    s.sendto(struct.pack(">HH", 4, block), addr)
    expected += 1
    if len(data) < 516:
        break
out.close()
print(f"tftp get {remote} OK")
