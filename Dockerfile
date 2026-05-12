FROM nginx:alpine

COPY nginx.conf /etc/nginx/nginx.conf.template

# envsubst replaces ${DB_HOST} and ${DB_PORT} at container startup
CMD ["/bin/sh", "-c", "envsubst '${DB_HOST} ${DB_PORT}' < /etc/nginx/nginx.conf.template > /etc/nginx/nginx.conf && nginx -g 'daemon off;'"]
