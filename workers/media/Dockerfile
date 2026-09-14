# Document scanner. Build from the repository root:
#   docker compose -f workers/media/compose.yaml up -d --build
# No npm dependencies: the worker uses Node built-ins only.
# node:24-bookworm-slim verified on Docker Hub, 2026-09-14 (docs/SOURCES.md).
FROM node:24-bookworm-slim

WORKDIR /app
COPY workers/media ./workers/media
COPY workers/storage/storage_purge.mjs ./workers/storage/storage_purge.mjs
COPY supabase/functions/documents-gateway/handler.mjs ./supabase/functions/documents-gateway/handler.mjs

ENV NODE_ENV=production
USER node
CMD ["node", "workers/media/scan_loop.mjs"]
