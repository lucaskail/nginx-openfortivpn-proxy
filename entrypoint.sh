#!/bin/bash
set -e

echo "[entrypoint] Starting openfortivpn..."
FORTIVPN_LOG=$(mktemp)

FORTIVPN_ARGS="${VPN_HOST}:${VPN_PORT} --username=${VPN_USER} --password=${VPN_PASSWORD}"
[ -n "$VPN_TRUSTED_CERT" ] && FORTIVPN_ARGS="$FORTIVPN_ARGS --trusted-cert=${VPN_TRUSTED_CERT}"
[ -n "$VPN_REALM" ] && FORTIVPN_ARGS="$FORTIVPN_ARGS --realm=${VPN_REALM}"

openfortivpn $FORTIVPN_ARGS > "$FORTIVPN_LOG" 2>&1 &
VPN_PID=$!

tail -f "$FORTIVPN_LOG" &
TAIL_PID=$!

echo "[entrypoint] Waiting for VPN tunnel..."
for i in $(seq 1 60); do
    if grep -q "Tunnel is up and running" "$FORTIVPN_LOG" 2>/dev/null; then
        echo "[entrypoint] VPN tunnel is up"
        break
    fi
    if [ $i -eq 60 ]; then
        echo "[entrypoint] ERROR: VPN tunnel did not come up in 60s"
        exit 1
    fi
    sleep 1
done

kill $TAIL_PID 2>/dev/null
wait $TAIL_PID 2>/dev/null || true

if [ -n "$VPN_DNS_SERVERS" ]; then
    echo "[entrypoint] Updating DNS: $VPN_DNS_SERVERS"
    printf "nameserver %s\n" $VPN_DNS_SERVERS > /etc/resolv.conf
fi

echo "[entrypoint] Starting nginx..."
envsubst '${DB_HOST} ${DB_PORT}' < /etc/nginx/nginx.conf.template > /etc/nginx/nginx.conf
nginx -g 'daemon off;' &
NGINX_PID=$!

echo "[entrypoint] Proxy listening on :${DB_PORT} → ${DB_HOST}:${DB_PORT}"
wait $VPN_PID
EXIT_CODE=$?

echo "[entrypoint] VPN exited (code $EXIT_CODE) — shutting down nginx"
kill $NGINX_PID 2>/dev/null
exit $EXIT_CODE
