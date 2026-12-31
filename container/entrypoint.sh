#!/bin/bash
# muse-netboot entrypoint — invariant gates first, then supervision.
#
# Gates (container REFUSES to start if any fails — a boot service that
# half-works is worse than one that is visibly down):
#   1. dnsmasq config exists and passes `dnsmasq --test`.
#   2. No `pxe-service` token anywhere in the dnsmasq config. Proven
#      2026-12-27: any pxe-service line makes the Lenovo UNDI firmwares
#      park after the DHCP ACK. This is the standing invariant.
#   3. TFTP tree ownership: every file under the TFTP root owned by the
#      dnsmasq service identity (99:100 — tftp-secure refuses anything
#      else). Asserted and repaired here, every start, so a bad deploy
#      tar can never silently break TFTP again.
#   4. The dispatcher and the Lenovo bootfile are readable by the
#      service user.
#
# Supervision: dnsmasq + nginx + the inventory listener, all in the
# foreground. If ANY of them exits, the container exits — Unraid shows
# the failure instead of the service limping on one leg.
set -u

CONF=/etc/muse-netboot/dnsmasq.conf
NGINX_CONF=/etc/muse-netboot/nginx.conf
TFTP_ROOT=/config/menus
SVC_UID=99
SVC_GID=100

fail() { echo "muse-netboot: FATAL: $*" >&2; exit 1; }

[ -f "$CONF" ] || fail "dnsmasq config missing: $CONF"
[ -f "$NGINX_CONF" ] || fail "nginx config missing: $NGINX_CONF"
[ -d "$TFTP_ROOT" ] || fail "TFTP root missing: $TFTP_ROOT"

if grep -Eq '^[[:space:]]*pxe-service|pxe-service=' "$CONF"; then
    fail "pxe-service token present in $CONF — forbidden (Lenovo UNDI parks on it)"
fi

dnsmasq --test -C "$CONF" >/dev/null 2>&1 || fail "dnsmasq --test failed on $CONF"

chown -R ${SVC_UID}:${SVC_GID} "$TFTP_ROOT" || fail "could not set ownership on $TFTP_ROOT"
for f in menu.ipxe muse-ipxe.efi; do
    runuser -u museboot -- test -r "$TFTP_ROOT/$f" \
        || fail "$TFTP_ROOT/$f not readable by the dnsmasq service user"
done

mkdir -p "$TFTP_ROOT/muse/reports"
echo "muse-netboot: gates passed — starting dnsmasq, nginx, inventory listener"

nginx -c "$NGINX_CONF" &
NGINX_PID=$!
node /opt/muse-netboot/inventory-listener.js &
LISTENER_PID=$!
dnsmasq -C "$CONF" --keep-in-foreground &
DNSMASQ_PID=$!

shutdown() {
    echo "muse-netboot: shutting down"
    kill $DNSMASQ_PID $NGINX_PID $LISTENER_PID 2>/dev/null
    wait $DNSMASQ_PID $NGINX_PID $LISTENER_PID 2>/dev/null
    exit 0
}
trap shutdown TERM INT

wait -n $DNSMASQ_PID $NGINX_PID $LISTENER_PID
echo "muse-netboot: a service exited — tearing down (fail loud, not half-up)" >&2
kill $DNSMASQ_PID $NGINX_PID $LISTENER_PID 2>/dev/null
exit 1
