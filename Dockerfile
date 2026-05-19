FROM ubuntu:24.04

RUN apt-get update && apt-get install -y --no-install-recommends \
    nginx \
    libnginx-mod-stream \
    openfortivpn \
    ppp \
    gettext-base \
    iproute2 \
    iptables \
    && rm -rf /var/lib/apt/lists/*

COPY nginx.conf /etc/nginx/nginx.conf.template
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
