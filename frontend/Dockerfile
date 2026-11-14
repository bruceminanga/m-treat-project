FROM --platform=$BUILDPLATFORM node:22.14.0-alpine@sha256:9bef0ef1e268f60627da9ba7d7605e8831d5b56ad07487d24d1aa386336d1944 AS builder

WORKDIR /app

COPY package*.json ./

RUN --mount=type=cache,target=/root/.npm \
    npm ci --prefer-offline --no-audit --no-fund

COPY . .
ENV NODE_ENV=production
ENV VITE_STANDALONE=true
RUN npm run build

# ------------------------------------------------------------------------------
# 2. Production Runtime Stage (Hardened Non-Root Nginx on Port 8080)
# ------------------------------------------------------------------------------
FROM nginx:alpine

COPY --from=builder /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/nginx.conf

RUN chmod -R a+rX /usr/share/nginx/html /etc/nginx

USER 10001
EXPOSE 8080

ENTRYPOINT ["nginx", "-g", "daemon off;"]