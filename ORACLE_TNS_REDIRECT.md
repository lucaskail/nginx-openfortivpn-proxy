# Oracle TNS Redirect Issue Through TCP Proxy

## Problem

When an Oracle client (e.g. Node.js `oracledb` / TypeORM) connects to an Oracle database
through a plain TCP proxy, the connection appears to succeed at the TCP/nginx level but the
application gets a **connection timeout**.

## Root Cause: TNS Redirect

Oracle's listener uses a two-step handshake:

1. The client sends a **TNS CONNECT** packet to the listener port (1521).
2. The listener responds with a **TNS REDIRECT** packet pointing to a dedicated server
   process at a *different address/port* (internal to the network), then closes the
   initial connection.
3. The client is expected to open a **second TCP connection** directly to that redirected
   address.

A plain TCP proxy only handles step 1. Step 3 is a new TCP connection that the Oracle client
attempts to make directly — bypassing the proxy entirely. That address is only reachable
inside the VPN, so the second connection goes nowhere and hangs until the driver's own
timeout fires.

## Why Nginx Logs [200]

Nginx sees the first connection as successful:

```
[info] *1 client 172.19.0.1:55040 connected to 0.0.0.0:1521
[info] *1 proxy 10.48.12.14:52978 connected to 10.250.11.15:1521
[info] *1 upstream disconnected, bytes from/to client:318/333, bytes from/to upstream:333/318
[200] client=172.19.0.1:55040 upstream=10.250.11.15:1521 connect_time=0.187s duration=0.293s
```

- **318 bytes client→upstream**: TNS CONNECT packet.
- **333 bytes upstream→client**: TNS REDIRECT packet.
- **upstream disconnected immediately**: the listener closes the connection after redirecting.
- **[200]**: nginx considers the proxied session complete — it has no visibility into what
  happens next at the Oracle protocol level.

The application timeout occurs on the second connection attempt that never goes through the
proxy.

## Why It Works Without the Proxy

When connecting directly (e.g. DBeaver with a local VPN client), the machine is already
inside the VPN network. The redirected address is reachable, so the client can open the
second connection successfully.

## Conclusions

- `SERVER=DEDICATED` in the connect string does **not** prevent TNS redirect. It requests a
  dedicated server process type but the redirect still occurs regardless.
- Routing the Oracle subnet through the container (`ip route add` + iptables `MASQUERADE`)
  did not work reliably due to iptables/nftables incompatibility on Ubuntu 24.04 and the
  difficulty of knowing in advance which internal IP the redirect will target.
- **`network_mode: host`** in docker-compose is the working solution when the API runs on
  the same host as the container. The VPN tunnel (`ppp0`) appears directly in the host's
  network namespace, so `openfortivpn` populates the host's routing table with VPN routes.
  The Oracle client can then follow the TNS redirect to any VPN-internal address
  transparently — identical to running the VPN natively on the host.
- This approach only works if the API and the proxy container run on the same machine.

## Solutions Suggested by Claude

### API on the same host as the container
Use `network_mode: host` in `docker-compose.yml` (current approach). The container's VPN
tunnel is shared with the host network namespace, giving the Oracle client full access to
VPN-internal addresses for redirect-following.

### API on a different server

**Option A — Oracle Connection Manager (CMAN)**
An Oracle-native proxy that fully understands the TNS protocol. CMAN handles the redirect
internally — it follows the redirect itself, then presents a single clean connection to the
remote client. The client never sees the internal IP. Requires installing Oracle CMAN
(bundled with Oracle Database Client) on the proxy host.

**Option B — WireGuard on the proxy host**
Run a WireGuard VPN server on the proxy host. The API server joins as a WireGuard peer and
gets a virtual IP that can reach the VPN-internal subnet. All connections — including the
ones initiated by TNS redirect-following — are routed through WireGuard. No Oracle-specific
configuration needed.

**Option C — Disable redirects on the Oracle server**
Set `USE_DEDICATED_SERVER=TRUE` in `sqlnet.ora` on the Oracle server. This makes the
listener handle connections itself without issuing a REDIRECT packet, so a plain nginx TCP
proxy works for any client from any network. Requires access to the Oracle server
configuration.

## Debugging Steps Used

1. Added nginx stream access log and error log to container stdout.
2. Observed that nginx logged [200] with tiny byte counts and sub-second duration on every
   connection attempt → identified the TNS REDIRECT pattern.
3. Confirmed service name (`ptaxtest`) was correct in `.env` and worked in DBeaver via
   direct connection — ruling out credentials/service name as the cause.
4. Concluded the proxy itself is working; the issue is the Oracle protocol redirect
   that the TCP proxy cannot follow.
