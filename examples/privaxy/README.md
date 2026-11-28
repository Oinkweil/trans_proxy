# trans_proxy + Privaxy gateway

A known-good setup for using trans_proxy as a transparent front end to
[Privaxy](https://github.com/Barre/privaxy), so LAN clients get Privaxy's
filtering without any proxy settings on the device.

```
[clients] --(gateway route)--> [VM: nftables redirect] --> trans_proxy :8443
                                                               |
                                                      HTTP CONNECT host:port
                                                               v
                                                      Privaxy 127.0.0.1:8100
                                                               |
                                                               v
                                                           Internet
```

## Layout this was built for

- Ubuntu VM on Proxmox, LAN interface `ens18`
- Privaxy running in Docker on the same VM, listening on `127.0.0.1:8100`
  (its HTTP proxy port)
- The VM is a gateway on the router (e.g. OPNsense); clients are steered to it
  by policy routing, so their traffic arrives on `ens18`

## Install

```bash
# 1. Binary (no Rust toolchain needed)
curl -fsSL https://raw.githubusercontent.com/Oinkweil/trans_proxy/main/scripts/install.sh | sudo sh

# 2. Service — either let trans_proxy generate it:
sudo trans_proxy --upstream-proxy 127.0.0.1:8100 --interface ens18 --sni --install
#    ...or use the copy in this folder:
sudo cp examples/privaxy/trans_proxy.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now trans_proxy

# 3. Check
systemctl status trans_proxy
journalctl -u trans_proxy -f      # shows "client -> host(ip:port) [connecting]" per connection
sudo nft list table ip transproxy
```

IP forwarding must be on for the VM to act as a gateway
(`net.ipv4.ip_forward=1` in `/etc/sysctl.d/`).

## Why `--sni` matters

trans_proxy only sees the destination IP of a redirected connection. Without a
hostname it sends `CONNECT 104.20.x.x:443`, and Privaxy can't match that against
domain-based filter lists — in particular, a Privaxy build where only *listed*
sites are inspected will never match anything.

`--sni` makes trans_proxy read the hostname from the TLS ClientHello and send
`CONNECT example.com:443` instead, so Privaxy's lists work as intended.

Notes:

- SNI only covers HTTPS on port 443. Plain HTTP and other ports go to Privaxy by
  IP unless `--dns` is also used (trans_proxy then answers clients' DNS on the
  gateway and maps IPs back to names). This setup doesn't use `--dns`.
- Without `--ports`, `--setup-firewall` redirects **all** TCP arriving on the
  interface. Add e.g. `--ports 80,443` to both the `ExecStartPre` and `ExecStart`
  lines to limit it.
- QUIC/HTTP-3 on port 443 is dropped by the firewall rules by default so browsers fall back to TCP
  (which can be proxied); Privaxy is an HTTP CONNECT proxy, so UDP can't be relayed.
- Clients must trust Privaxy's CA certificate for it to filter HTTPS.

## Updating

```bash
curl -fsSL https://raw.githubusercontent.com/Oinkweil/trans_proxy/main/scripts/install.sh | sudo sh
```

The script stops the service, swaps the binary and restarts it. Pin a version
with `VERSION=v0.9.1`.
