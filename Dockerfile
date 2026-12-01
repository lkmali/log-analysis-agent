# syntax=docker/dockerfile:1

# Next.js 15 app built with `output: "standalone"` (see next.config.ts).
# Targets:
#   runner   (default) slim production image: `node server.js`
#   migrate  one-shot job that applies db/migrations/*.sql (needs tsx from devDeps)
#
# Build for AWS Graviton (arm64) or x86 with e.g.:
#   docker buildx build --platform linux/amd64 -t log-analysis-agent .

ARG NODE_VERSION=22-alpine

# ---------- DEPS ----------
FROM node:${NODE_VERSION} AS deps
WORKDIR /app
RUN apk add --no-cache libc6-compat
RUN npm config set fetch-retries 5 \
 && npm config set fetch-retry-mintimeout 20000 \
 && npm config set fetch-retry-maxtimeout 120000
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

# ---------- BUILD ----------
FROM node:${NODE_VERSION} AS builder
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY --from=deps /app/node_modules ./node_modules
COPY . .
RUN npm run build

# ---------- MIGRATE (one-shot job) ----------
# docker compose --profile migrate run --rm migrate
FROM node:${NODE_VERSION} AS migrate
WORKDIR /app
ENV NODE_ENV=production
COPY --from=deps /app/node_modules ./node_modules
COPY package.json tsconfig.json tsconfig.base.json ./
COPY backend ./backend
COPY db ./db
USER node
# Run tsx directly: `npm run db:migrate` uses --env-file=.env, which doesn't exist in the
# container (env vars are injected by compose / ECS instead).
CMD ["npx", "tsx", "backend/db/migrate.ts"]

# ---------- RUNNER (default) ----------
FROM node:${NODE_VERSION} AS runner
WORKDIR /app

ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0

# Standalone server + its traced node_modules, plus static assets (not included in standalone)
COPY --from=builder --chown=node:node /app/.next/standalone ./
COPY --from=builder --chown=node:node /app/.next/static ./.next/static

USER node
EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/api/health || exit 1

CMD ["node", "server.js"]
