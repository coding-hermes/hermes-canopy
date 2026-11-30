# Canopy — Multi-stage production build
#
# Stage 1: Build the frontend
FROM node:22-alpine AS frontend-builder

WORKDIR /src/frontend
COPY frontend/package.json frontend/package-lock.json* ./
RUN npm ci

COPY frontend/ .
RUN npm run build

# Stage 2: Build the Go binary with the SPA embedded (single-binary UI).
# The runtime image serves / from the binary itself: the Vite output is staged
# where the embed seam expects it (internal/webui/dist) and canopyd is built
# with -tags embedui, so internal/webui/spa_embed.go compiles the SPA into the
# binary and the catch-all route serves index.html + assets — no separate
# static file server is needed.
FROM golang:1.25-alpine AS go-builder

RUN apk add --no-cache git ca-certificates tzdata

WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download

COPY . .
# Stage the Vite output where the embed seam expects it. go:embed cannot reach
# outside its own package dir (internal/webui/spa_embed.go embeds all:dist),
# and a single COPY of the built dist overwrites both staging spots — the
# legacy frontend/dist copy (kept for tools/docs that reference it) and the
# embed location internal/webui/dist.
COPY --from=frontend-builder /src/frontend/dist ./frontend/dist
COPY --from=frontend-builder /src/frontend/dist ./internal/webui/dist

# Build identity (R14-03 / GAP-100): stamp the same three ldflags variables
# `make build` carries, so the containerized binary names its own build exactly
# like the Makefile path does. `.git` is dockerignored (not reliably present in
# the build context), so version/commit/build_time come in as build args — see
# docker-compose.yml and `make docker`, which compute them at build time.
# Defaults mirror the Makefile's fallbacks (dev / unknown).
ARG CANOPY_VERSION=dev
ARG CANOPY_COMMIT=unknown
ARG CANOPY_BUILD_TIME=unknown
RUN CGO_ENABLED=0 go build \
    -tags embedui \
    -ldflags="-X main.version=${CANOPY_VERSION} -X main.commit=${CANOPY_COMMIT} -X main.buildTime=${CANOPY_BUILD_TIME}" \
    -o /build/canopyd ./cmd/canopyd

# Stage 3: Minimal runtime image
FROM alpine:3.21

RUN apk add --no-cache ca-certificates tzdata

COPY --from=go-builder /build/canopyd /usr/local/bin/canopyd

EXPOSE 8080

ENTRYPOINT ["canopyd"]
CMD ["serve"]
