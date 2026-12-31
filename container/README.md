# muse-netboot container source

The complete `muse-netboot` image source — the netboot service that installs the fleet over the network. Design and the rules that keep PXE installs from going wrong: [Netboot](../docs/netboot.md).

Files (view on GitHub):

- [Dockerfile](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/Dockerfile)
- [entrypoint.sh](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/entrypoint.sh)
- [dnsmasq.conf](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/dnsmasq.conf)
- [nginx.conf](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/nginx.conf)
- [inventory-listener.js](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/inventory-listener.js)
- [my-muse-netboot.xml](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/my-muse-netboot.xml)
- [probe.py](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/probe.py)
- [tftpget.py](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/tftpget.py)
- [staging-test.sh](https://github.com/jozefaz/muse-fleet-servers/blob/main/container/staging-test.sh)
