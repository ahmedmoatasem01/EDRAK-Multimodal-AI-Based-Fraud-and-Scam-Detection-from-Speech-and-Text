# Caddy with the part that looks at a connection before it is opened (caddy-l4). See the Caddyfile.
FROM caddy:2.11.9-builder-alpine AS build
RUN xcaddy build v2.11.9 --with github.com/mholt/caddy-l4@v0.1.3

FROM caddy:2.11.9-alpine
COPY --from=build /usr/bin/caddy /usr/bin/caddy
