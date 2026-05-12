# VPN Proxy POC

A containerized nginx TCP proxy that forwards database connections through a VPN tunnel running on the host machine.

## Architecture

```
Backend API (host)
      │
      └──► localhost:${DB_PORT}
                 │
           [Docker container]
           nginx stream proxy
                 │
           ${DB_HOST}:${DB_PORT}
                 │
             [VPN tunnel (running on the HOST machine)]
                 │
            Oracle DB (remote)
```

## Requirements

- Docker + Docker Compose
- VPN connected on the host machine before starting the container

## Configuration

Edit `.env` to set the target database host and port:

```env
DB_HOST=your-db-host.internal
DB_PORT=1521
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

The container uses `network_mode: host`, which means it shares the host's network stack and can route traffic through the VPN tunnel interface (`tun0`). Without this, the container would be isolated in its own network namespace and unable to reach VPN-only hosts.

nginx is configured with the `stream` module for raw TCP proxying (as opposed to HTTP), which is required for Oracle DB connections.

## Notes

- `.env` contains sensitive host information — do not commit it to version control.
- nginx resolves the `DB_HOST` hostname at startup. If the DNS record changes, restart the container.
