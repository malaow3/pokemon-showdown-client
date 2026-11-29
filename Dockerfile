# Build stage (upstream requires Node.js >= 24.12.0)
FROM node:24-bookworm-slim AS builder

# Commit that produced this image; passed in by CI (--build-arg GIT_SHA=...)
ARG GIT_SHA=unknown
ARG POKEBIN_HOST=pokebin.com

WORKDIR /app

# Copy dependency manifests
COPY package.json package-lock.json deno.lock* ./

# Install Node deps needed by the build script
RUN --mount=type=cache,target=/root/.npm \
    npm ci

# Copy source files
COPY . .

# Build the client with remote news fallback when local news is unavailable.
# The normal incremental build skips graphics.js when it is absent, so force
# the battle animation bundle afterward. `update full` exits with code 2 when
# generated data files (data/pokedex.js etc.) can't be cachebusted. They're
# intentionally absent from this image and are served from upstream by nginx
# (see /data/ in nginx.conf), so tolerate exit code 2 only.
RUN export CLIENT_REMOTE_NEWS=1 \
    && POKEBIN_HOST="$POKEBIN_HOST" npm run build \
    && rm -f play.pokemonshowdown.com/data/graphics.js play.pokemonshowdown.com/data/graphics.js.map \
    && { node build-tools/update full || [ "$?" -eq 2 ]; }

# Stamp the built commit so the running deployment can be identified at runtime
# (served uncached at /version.txt — see nginx.conf).
RUN echo "$GIT_SHA" > play.pokemonshowdown.com/version.txt

# API/proxy stage
FROM denoland/deno:2.3.3 AS deno-server

WORKDIR /app

# Copy built assets and server
COPY --from=builder /app/play.pokemonshowdown.com ./play.pokemonshowdown.com
COPY --from=builder /app/server.ts ./server.ts
COPY --from=builder /app/package.json ./package.json
COPY --from=builder /app/deno.lock* ./

# Cache deno dependencies
RUN --mount=type=cache,target=/root/.cache/deno \
    deno cache server.ts

# Expose the port
EXPOSE 4000

ENV PORT=4000

# Run the server
CMD ["deno", "run", "--allow-net", "--allow-read", "--allow-env", "server.ts"]

# Static nginx stage
FROM nginx:1.27-alpine AS nginx

COPY --from=builder /app/play.pokemonshowdown.com /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
