# syntax=docker/dockerfile:1

# ---- deps: install with bun (lockfile-faithful) ----
FROM oven/bun:1.4.5 AS deps
WORKDIR /app
COPY package.json bun.lock ./
RUN bun install --frozen-lockfile

# ---- build: compile Next.js, emit standalone output ----
# Built on Node, not Bun: in oven/bun `node` is a symlink to bun, and Bun's runtime segfaults
# during `next build` on Next 16.3+.
FROM node:24-slim AS build
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
RUN ./node_modules/.bin/next build

# ---- runtime: minimal node image running the standalone server ----
FROM node:24-slim AS runner
WORKDIR /app
ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1
ENV PORT=3000
ENV HOSTNAME=0.0.0.0

# Pull Debian security patches the base image hasn't picked up yet.
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*

# The standalone server runs with `node` only — strip npm/npx/corepack/yarn to shrink
# the attack surface and image size.
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx \
    /usr/local/lib/node_modules/corepack /usr/local/bin/corepack \
    /opt/yarn-v* /usr/local/bin/yarn /usr/local/bin/yarnpkg

RUN chown node:node /app
USER node

COPY --from=build --chown=node:node /app/.next/standalone ./
COPY --from=build --chown=node:node /app/.next/static ./.next/static
COPY --from=build --chown=node:node /app/public ./public

EXPOSE 3000
CMD ["node", "server.js"]
