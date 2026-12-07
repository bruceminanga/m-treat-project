# syntax=docker/dockerfile:1

# ==============================================================================
# 1. Builder Stage (runs natively on host CPU via $BUILDPLATFORM)
# ==============================================================================
FROM --platform=$BUILDPLATFORM node:22.14.0-alpine@sha256:9bef0ef1e268f60627da9ba7d7605e8831d5b56ad07487d24d1aa386336d1944 AS builder

WORKDIR /app

COPY package*.json ./
RUN --mount=type=cache,target=/root/.npm \
    npm ci --prefer-offline --no-audit --no-fund

COPY . .

# Keep NODE_ENV=production AFTER npm ci so Vite/devDependencies still install
ENV NODE_ENV=production \
    VITE_STANDALONE=true

RUN npm run build

# ==============================================================================
# 2. Distroless Production Runtime (Non-Root Nginx on Port 8080, No Shell)
# ==============================================================================
FROM cgr.dev/chainguard/nginx:latest AS runtime

# Copy static assets & config directly with final permissions (avoids extra chmod layer)
COPY --from=builder --chown=0:65532 --chmod=a+rX /app/dist /usr/share/nginx/html
COPY --chown=0:65532 --chmod=0644 nginx.conf /etc/nginx/nginx.conf

USER 65532:65532
EXPOSE 8080

ENTRYPOINT ["nginx", "-g", "daemon off;"]