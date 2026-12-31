#!/usr/bin/env python3
"""Parameterised DHCP offer probe for muse-netboot staging + cutover.

Sends one DISCOVER with a caller-chosen client MAC and PXE arch, then
reports every OFFER received: server-id, yiaddr, siaddr, bootfile
(option 67 / BOOTP file field), and whether option 43 (PXE) is present
— it must NEVER be, per the Lenovo UNDI invariant.

Usage: probe.py <mac> <arch> [listen_seconds]
  arch: 0 = BIOS, 7/9 = EFI64, -1 = no PXE options (plain client)
Runs inside a container/host attached to the segment under test.
Exit code 0 if at least one offer arrived, 1 otherwise.
"""
import socket
import struct
import sys
import time

MAC = bytes.fromhex(sys.argv[1].replace(":", ""))
ARCH = int(sys.argv[2])
LISTEN = float(sys.argv[3]) if len(sys.argv) > 3 else 6.0
XID = 0x4D555345  # 'MUSE'


def build_discover():
    pkt = bytearray(240)
    pkt[0] = 1
    pkt[1] = 1
    pkt[2] = 6
    struct.pack_into(">I", pkt, 4, XID)
    struct.pack_into(">H", pkt, 10, 0x8000)
    pkt[28:34] = MAC
    struct.pack_into(">I", pkt, 236, 0x63825363)
    opts = bytearray()
    opts += bytes([53, 1, 1])
    if ARCH >= 0:
        vc = b"PXEClient:Arch:%05d:UNDI:003016" % ARCH
        opts += bytes([60, len(vc)]) + vc
        opts += bytes([97, 17, 0]) + MAC + bytes(10)
        opts += bytes([93, 2, 0, ARCH])
        opts += bytes([94, 3, 1, 3, 16])
    opts += bytes([55, 7, 1, 3, 6, 51, 54, 66, 67])
    opts += bytes([255])
    return bytes(pkt) + bytes(opts)


def parse_offer(data):
    yiaddr = socket.inet_ntoa(data[16:20])
    siaddr = socket.inet_ntoa(data[20:24])
    file_field = data[108:236].split(b"\x00")[0].decode("ascii", "replace")
    opts = {}
    i = 240
    while i < len(data):
        code = data[i]
        if code == 255:
            break
        if code == 0:
            i += 1
            continue
        ln = data[i + 1]
        opts[code] = data[i + 2:i + 2 + ln]
        i += 2 + ln
    sid = socket.inet_ntoa(opts[54]) if 54 in opts else "?"
    o66 = socket.inet_ntoa(opts[66]) if 66 in opts and len(opts[66]) == 4 else None
    o67 = opts.get(67, b"").decode("ascii", "replace")
    return {
        "yiaddr": yiaddr, "siaddr": siaddr, "server_id": sid,
        "opt66": o66, "opt67": o67 or None, "file_field": file_field or None,
        "opt43_present": 43 in opts,
        "options": sorted(opts.keys()),
    }


def main():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("", 68))
    s.sendto(build_discover(), ("255.255.255.255", 67))
    s.settimeout(0.5)
    offers = []
    end = time.time() + LISTEN
    while time.time() < end:
        try:
            data, _ = s.recvfrom(2048)
        except socket.timeout:
            continue
        if len(data) < 240 or data[0] != 2:
            continue
        xid_back, = struct.unpack(">I", data[4:8])
        if xid_back != XID:
            continue
        offers.append(parse_offer(data))
    s.close()
    print(f"== DISCOVER mac={sys.argv[1]} arch={ARCH} -> {len(offers)} offer(s)")
    for o in offers:
        print(f"   server-id={o['server_id']} yiaddr={o['yiaddr']} siaddr={o['siaddr']} "
              f"opt66={o['opt66']} opt67={o['opt67']!r} file={o['file_field']!r} "
              f"opt43={'PRESENT!!' if o['opt43_present'] else 'absent'} opts={o['options']}")
    sys.exit(0 if offers else 1)


if __name__ == "__main__":
    main()
