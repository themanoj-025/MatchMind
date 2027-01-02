# ── Match-Mind — Multi-stage Docker Build ───────────────────────────────────
# Targets:
#   backend  — Express + Prisma (Node 25-slim, glibc for Prisma engines)
#   frontend — Vite-built React SPA (Node 25-alpine → nginx)
#
# Usage:
#   docker compose up               # builds both services
#   docker build --target backend .  # backend only
#   docker build --target frontend . # frontend only
# ────────────────────────────────────────────────────────────────────────────

# ════════════════════════════════════════════════════════════════════════════
# BACKEND — Express + Prisma (glibc required for Prisma query engine)
# ════════════════════════════════════════════════════════════════════════════
FROM node:25-slim@sha256:81db02c4b671288a03915da9534dbd54f96d0e7c24d80ccc54f5b36b2e684370 AS backend-builder

WORKDIR /app

# Copy workspace manifests for dependency install (root lockfile drives
# the whole workspace tree — npm needs every workspace's package.json)
COPY package.json package-lock.json* ./
COPY backend/package.json backend/
COPY frontend/package.json frontend/
COPY packages/shared-types/package.json packages/shared-types/

# System deps for Prisma (OpenSSL + glibc)
RUN apt-get update \
    && apt-get install -y --no-install-recommends openssl ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN npm ci --ignore-scripts

# Copy source
COPY backend/ backend/
COPY packages/ packages/

# Build shared-types first (backend imports its compiled dist/)
WORKDIR /app/packages/shared-types
RUN npm run build

# Generate Prisma client
WORKDIR /app/backend
RUN mkdir -p /app/docs && npx prisma generate

# Compile TypeScript
RUN npx tsc --module commonjs --moduleResolution node --ignoreDeprecations 6.0

# Mirror JSON assets into dist tree
RUN mkdir -p /app/backend/dist/src/config /app/backend/dist/src/data && \
    cp -r /app/backend/src/config/. /app/backend/dist/src/config/ && \
    cp -r /app/backend/src/data/. /app/backend/dist/src/data/

# Production runner
FROM node:25-slim@sha256:81db02c4b671288a03915da9534dbd54f96d0e7c24d80ccc54f5b36b2e684370 AS backend

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends openssl \
    && rm -rf /var/lib/apt/lists/*

# Remove npm to eliminate known advisories in bundled deps
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx

# Non-root user
RUN groupadd --gid 1001 nodejs && \
    useradd --uid 1001 --gid nodejs --shell /bin/false --create-home nodejs

COPY --from=backend-builder --chown=nodejs:nodejs /app/backend/package.json ./package.json
COPY --from=backend-builder --chown=nodejs:nodejs /app/backend/dist ./dist
COPY --from=backend-builder --chown=nodejs:nodejs /app/node_modules ./node_modules
COPY --from=backend-builder --chown=nodejs:nodejs /app/packages/shared-types ./packages/shared-types

USER nodejs

ENV NODE_ENV=production
ENV PORT=5000

EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=10s --start-period=15s --retries=3 \
  CMD ["node", "-e", "require('http').get('http://localhost:5000/api/health', r => process.exit(r.statusCode === 200 ? 0 : 1)).on('error', () => process.exit(1))"]

CMD ["node", "dist/src/index.js"]

# ════════════════════════════════════════════════════════════════════════════
# FRONTEND — Vite React SPA → nginx
# ════════════════════════════════════════════════════════════════════════════
FROM node:25-alpine@sha256:bdf2cca6fe3dabd014ea60163eca3f0f7015fbd5c7ee1b0e9ccb4ced6eb02ef4 AS frontend-build

WORKDIR /app

# Workspace manifests (root lockfile drives the install). The frontend
# depends on the workspace-internal @matchmind/shared-types — it must be
# linked from packages/, not fetched from the npm registry (404).
COPY package.json package-lock.json* ./
COPY backend/package.json backend/
COPY frontend/package.json frontend/
COPY packages/shared-types/package.json packages/shared-types/
RUN npm ci --no-audit --no-fund

COPY frontend/ frontend/
COPY packages/ packages/

# Build shared-types (frontend imports it)
WORKDIR /app/packages/shared-types
RUN npm run build

# Build frontend
WORKDIR /app/frontend
RUN npm run build

# Production runner — nginx for static SPA
FROM nginx:alpine@sha256:25a0ee122bb000ec1286aa01f6dd34c8e01fb1a2c730e723398c513093cdc2c8 AS frontend

# SPA fallback for client-side routing
RUN echo 'server { \
    listen 3000; \
    root /usr/share/nginx/html; \
    index index.html; \
    location / { \
        try_files $uri $uri/ /index.html; \
    } \
    location /api { \
        proxy_pass http://backend:5000; \
        proxy_set_header Host $host; \
        proxy_set_header X-Real-IP $remote_addr; \
    } \
}' > /etc/nginx/conf.d/default.conf

COPY --from=frontend-build /app/frontend/dist /usr/share/nginx/html

EXPOSE 3000

STOPSIGNAL SIGTERM
CMD ["nginx", "-g", "daemon off;"]
