# PROTOTYPE - throwaway. See README.md.
FROM node:24-bookworm AS build
WORKDIR /app
COPY package.json package-lock.json tsconfig.json ./
# The "ca" secret is optional: only needed behind a TLS-inspecting proxy.
RUN --mount=type=secret,id=ca \
  if [ -s /run/secrets/ca ]; then export NODE_EXTRA_CA_CERTS=/run/secrets/ca; fi; npm ci
COPY src ./src
RUN npm run build && npm prune --omit=dev

FROM node:24-bookworm
RUN git config --system --add safe.directory '*'
WORKDIR /app
COPY --from=build /app/package.json ./
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY scripts/prototype-omni-compose/wait-for-omni.cjs scripts/prototype-omni-compose/dashboard.cjs /app/proto/
# No update check, no Google Cloud metadata-server probe, and no detached
# daemon (it would die with the container).
ENV METADATA_SERVER_DETECTION=none \
  SPANNERCG_NO_UPDATE_CHECK=1 SPANNERCG_NO_DAEMON=1 HOME=/tmp XDG_CONFIG_HOME=/config
WORKDIR /repo
ENTRYPOINT ["node", "--liftoff-only", "/app/dist/bin/codegraph.js"]
