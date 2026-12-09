# Bun installs dependencies; Node 24 builds and runs the app, as before.
# Every stage is Alpine (musl), so Bun comes from the matching Alpine image.
# Images are pinned by digest; Renovate keeps the tags and digests current.
FROM oven/bun:1.4.0-alpine@sha256:07235578f79ef8c6f97d94aee7938e76f5cdba5f21ae5dbfdd3d3d38058437eb AS bun

FROM node:24-alpine@sha256:c20202e30389495313c0525dea9595a486ff2b09dda6bdf40bf95706e2498a54 AS development-dependencies-env
COPY --from=bun /usr/local/bin/bun /usr/local/bin/bun
WORKDIR /app
# --frozen-lockfile: install exactly what bun.lock records, never re-resolve.
# trustedDependencies is empty, so no dependency install scripts run.
COPY ./package.json bun.lock /app/
RUN bun install --frozen-lockfile

FROM node:24-alpine@sha256:c20202e30389495313c0525dea9595a486ff2b09dda6bdf40bf95706e2498a54 AS production-dependencies-env
COPY --from=bun /usr/local/bin/bun /usr/local/bin/bun
WORKDIR /app
COPY ./package.json bun.lock /app/
RUN bun install --frozen-lockfile --production

FROM node:24-alpine@sha256:c20202e30389495313c0525dea9595a486ff2b09dda6bdf40bf95706e2498a54 AS build-env
COPY --from=bun /usr/local/bin/bun /usr/local/bin/bun
COPY . /app/
COPY --from=development-dependencies-env /app/node_modules /app/node_modules
WORKDIR /app
ARG CARDANO_NETWORK=preprod
ARG VITE_CARDANO_NETWORK=preprod
ENV CARDANO_NETWORK=$CARDANO_NETWORK
ENV VITE_CARDANO_NETWORK=$VITE_CARDANO_NETWORK
RUN bun run build

FROM node:24-alpine@sha256:c20202e30389495313c0525dea9595a486ff2b09dda6bdf40bf95706e2498a54
ARG CARDANO_NETWORK=preprod
ARG VITE_CARDANO_NETWORK=preprod
ENV HOST=0.0.0.0
ENV PORT=3000
ENV CARDANO_NETWORK=$CARDANO_NETWORK
ENV VITE_CARDANO_NETWORK=$VITE_CARDANO_NETWORK
EXPOSE 3000
COPY ./package.json /app/
COPY ./db /app/db
COPY ./scripts/postgres-migrate.mjs ./scripts/harden-sensitive-state.mjs ./scripts/healthcheck.mjs /app/scripts/
COPY --from=production-dependencies-env /app/node_modules /app/node_modules
COPY --from=build-env /app/build /app/build
WORKDIR /app
HEALTHCHECK --interval=30s --timeout=6s --start-period=30s --retries=3 CMD ["node", "scripts/healthcheck.mjs"]
CMD ["npm", "run", "start"]
