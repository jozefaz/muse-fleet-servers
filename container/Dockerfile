# muse-netboot:1.0.0 — purpose-built replacement for the stock
# netbootxyz container (see docs/netboot.md in this repo). Ours end to end: dnsmasq (DHCP authoritative for VLAN 80
# + TFTP) + nginx (boot/payload tree over HTTP) + the inventory report
# listener, supervised by entrypoint.sh with start-time invariant gates.
#
# Config is NOT baked into template strings: dnsmasq.conf / nginx.conf
# ship in the repo and deploy as FILES via the appdata config bind
# (/etc/muse-netboot). The copies below are the image defaults so the
# container also runs standalone for staging tests.
FROM debian:13

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
      dnsmasq nginx nodejs util-linux procps iproute2 \
 && rm -rf /var/lib/apt/lists/*

# Service identity 99:100 — the nbxyz-equivalent. tftp-secure only
# serves files owned by the dnsmasq --user identity; the appdata tree
# already carries 99:100 (Unraid nobody:users), so this lines up.
RUN getent group 100 >/dev/null || groupadd -g 100 users; \
    id museboot >/dev/null 2>&1 || useradd -u 99 -g 100 -M -s /usr/sbin/nologin museboot

COPY dnsmasq.conf nginx.conf /etc/muse-netboot/
COPY inventory-listener.js /opt/muse-netboot/inventory-listener.js
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 755 /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
