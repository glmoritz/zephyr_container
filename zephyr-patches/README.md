# Patches to Zephyr, applied by the image

`Dockerfile.moritz` checks out the pinned Zephyr commit and applies every
`*.patch` here, in name order, with `git apply`. A patch that no longer
applies fails the image build: re-port it before moving the pin.

They are applied to the working tree, not committed, so the build banner
keeps the upstream commit (`Booting Zephyr OS build 41dcb539e918`).

| Patch | What it fixes |
|---|---|
| `zephyr_ethernet_mcast_null_guard.patch` | Ethernet L2 dereferenced the IP header of a packet that has none (TX-pool exhaustion), a fatal load fault on the ESP32-S3 |
| `zephyr_mbedtls_session_tickets_ungate.patch` | `MBEDTLS_SSL_SESSION_TICKETS` was defined only inside the TLS 1.3 block, so TLS 1.2 (RFC 5077) tickets could not be enabled |
| `zephyr_shell_telnet_replace_stale_client.patch` | the single-client telnet shell dropped every new connection while a stale one held the slot; the new one now replaces it |
| `zephyr_sockets_recvq_close_race_leak.patch` | a segment racing `zsock_close()` was queued after the flush and its net_pkt leaked for good, slowly draining the RX pool |
| `zephyr_tcp_connect_no_src_addr.patch` | `connect()` stored `::` as the local address while the only global IPv6 address was still in DAD; every SYN-ACK was answered with a RST until the 10 s timeout. It now fails at once with `-EADDRNOTAVAIL` |

Each patch starts with a header (what, why, where it was found) before the
diff; `git apply` skips it.

They were carried in `hello_eink/patches/` and applied by hand inside the
container until 2026-12-08; this is now the only copy.
