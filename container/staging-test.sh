#!/bin/bash
# muse-netboot staging test — the build host, ISOLATED docker network only.
# The 10.20.80.0/24 subnet here is a private docker bridge on the build host;
# the real VLAN 80 never sees this DHCP server.
set -u
cd ~
docker run --rm -v ~/nbtest-appdata:/x alpine sh -c "rm -rf /x/menus /x/config" 2>/dev/null; mkdir -p ~/nbtest-appdata
tar -C ~/nbtest-appdata -xf ~/nbtest-seed.tar || { echo "SEED EXTRACT FAILED"; exit 1; }
sed -i "s/^user museboot;/user museboot users;/" ~/nbtest-appdata/config/nginx.conf # seed tar predates the nginx user fix; production appdata already carries it
docker rm -f nbtest-server nbtest-client >/dev/null 2>&1
docker network rm nbtest >/dev/null 2>&1
docker network create --subnet 10.20.80.0/24 --gateway 10.20.80.254 nbtest >/dev/null || { echo "NET CREATE FAILED"; exit 1; }
docker run -d --name nbtest-server --network nbtest --ip 10.20.80.14 \
  --cap-add=NET_ADMIN \
  -v ~/nbtest-appdata:/config \
  -v ~/nbtest-appdata/config:/etc/muse-netboot:ro \
  muse-netboot:1.0.0 >/dev/null || { echo "SERVER START FAILED"; docker logs nbtest-server; exit 1; }
sleep 4
echo "===== server logs (gates) ====="
docker logs nbtest-server 2>&1 | head -20
docker run -d --name nbtest-client --network nbtest --ip 10.20.80.99 \
  -v ~/muse-netboot-build:/build:ro python:3-alpine sleep infinity >/dev/null
sleep 2
echo "===== DHCP probes ====="
docker exec nbtest-client python3 /build/probe.py 52:54:00:aa:bb:cc 7 5
docker exec nbtest-client python3 /build/probe.py 02:00:00:00:01:02 7 5
docker exec nbtest-client python3 /build/probe.py 02:00:00:00:01:04 7 5
docker exec nbtest-client python3 /build/probe.py 52:54:00:aa:bb:dd 0 5
docker exec nbtest-client python3 /build/probe.py 52:54:00:aa:bb:ee -1 5
echo "===== TFTP byte-compare ====="
docker exec nbtest-client python3 /build/tftpget.py 10.20.80.14 menu.ipxe /tmp/menu.ipxe
docker exec nbtest-client python3 /build/tftpget.py 10.20.80.14 muse-ipxe.efi /tmp/muse-ipxe.efi
docker exec nbtest-client sha256sum /tmp/menu.ipxe /tmp/muse-ipxe.efi
sha256sum ~/nbtest-appdata/menus/menu.ipxe ~/nbtest-appdata/menus/muse-ipxe.efi
echo "===== HTTP ====="
docker exec nbtest-client python3 -c "
import urllib.request
for p in ['/menu.ipxe', '/muse/ipxe/inventory.ipxe', '/muse/ipxe/target-debian13.ipxe', '/muse/preseed/inventory.cfg']:
    r = urllib.request.urlopen('http://10.20.80.14' + p, timeout=10)
    body = r.read()
    print(p, r.status, len(body))
r = urllib.request.urlopen(urllib.request.Request('http://10.20.80.14/muse/installer/linux', headers={'Range': 'bytes=0-1023'}), timeout=15)
print('/muse/installer/linux range', r.status, len(r.read()))
"
echo "===== listener POST ====="
docker exec nbtest-client python3 -c "
import urllib.request
r = urllib.request.urlopen(urllib.request.Request('http://10.20.80.14:8099/inventory', data=b'STAGING-TEST-REPORT', method='POST'), timeout=10)
print('POST', r.status, r.read())
r = urllib.request.urlopen('http://10.20.80.14:8099/', timeout=10)
print('GET', r.status, r.read())
"
sleep 1
ls -la ~/nbtest-appdata/menus/muse/reports/ | grep -i staging || true
grep -rl "STAGING-TEST-REPORT" ~/nbtest-appdata/menus/muse/reports/ || echo "REPORT FILE MISSING"
echo "===== server processes ====="
docker exec nbtest-server ps aux | grep -E 'dnsmasq|nginx|node' | grep -v grep
echo "===== STAGING DONE ====="
