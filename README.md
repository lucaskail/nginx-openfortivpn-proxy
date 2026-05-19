# VPN Proxy POC

A containerized nginx TCP proxy that runs openfortivpn inside the container and forwards database connections through the VPN tunnel.

## Architecture

```
Backend API (host)
      │
      └──► localhost:${DB_PORT}
                 │
           [Docker container]
           openfortivpn (ppp0)
                 │
           nginx stream proxy
                 │
           ${DB_HOST}:${DB_PORT}
                 │
            Oracle DB (remote)
```

## Requirements

- Docker + Docker Compose
- VPN credentials (see Configuration)

## Configuration

Fill in `.env`:

```env
DB_HOST=your-db-host.internal
DB_PORT=1521

VPN_HOST=vpn.example.com
VPN_PORT=443
VPN_USER=your-username
VPN_PASSWORD=your-password
VPN_TRUSTED_CERT=              # optional: certificate fingerprint to trust
VPN_REALM=                     # optional: VPN realm/domain
VPN_DNS_SERVERS=               # optional: space-separated IPs, e.g. "10.0.0.1 10.0.0.2"
```

## Usage

```bash
# Start the proxy
docker compose up --build -d

# Stop the proxy
docker compose down

# View logs
docker compose logs -f
```

Once running, your backend connects to `localhost:${DB_PORT}` and traffic is forwarded to the DB host through the VPN.

## How it works

The entrypoint starts openfortivpn inside the container, waits for the tunnel (`ppp0`) to be fully up, then starts nginx. nginx is configured with the `stream` module for raw TCP proxying (required for Oracle DB connections).

The container runs with `privileged: true` and `/dev/ppp` mounted so that openfortivpn can create the PPP tunnel interface.

## Notes

- `.env` contains sensitive credentials — do not commit it to version control.
- nginx resolves `DB_HOST` at startup. If the DNS record changes, restart the container.
- `VPN_DNS_SERVERS` overwrites `/etc/resolv.conf` inside the container — use this if the DB hostname is only resolvable via the VPN's DNS.
