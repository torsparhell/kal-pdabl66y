# Brev-lytteren: bare Node 22 fra Alpine 3.21 (innebygd WebSocket for HA-knappene) (virker på 32-bit Pi/armv7, aarch64 og amd64)
FROM alpine:3.21
RUN apk add --no-cache nodejs ca-certificates
WORKDIR /app
COPY lytter.mjs /app/lytter.mjs
CMD ["node", "/app/lytter.mjs"]
