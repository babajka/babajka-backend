# syntax=docker/dockerfile:1
# DRAFT for babajka-frontend (the current app, not v3). It belongs in that repo; until then:
#   docker build -f infra/frontend.Dockerfile --build-arg WIR_ENV=staging \
#     --build-arg BACKEND_URL=https://api.wir.by \
#     --secret id=google_key,env=BABAJKA_GOOGLE_API_KEY ../babajka-frontend
# Needs the lib and assets submodules checked out.
FROM node:18-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
# postinstall downloads translations; that is the separate step below.
RUN npm ci --ignore-scripts
COPY . .
RUN --mount=type=secret,id=google_key,required=true \
  export BABAJKA_GOOGLE_API_KEY="$(cat /run/secrets/google_key)" \
  && node bin/fetchDict.js && node bin/fetchTeam.js
# Both are built into the pages, so staging and production need separate images. The build
# prerenders the home page and games from BACKEND_URL, so that API must be up.
ARG WIR_ENV
ARG BACKEND_URL
RUN test "$WIR_ENV" = staging || test "$WIR_ENV" = production
RUN test -n "$BACKEND_URL"
RUN WIR_ENV=$WIR_ENV BACKEND_URL=$BACKEND_URL NODE_ENV=production NODE_OPTIONS=--openssl-legacy-provider npx next build
RUN npm prune --omit=dev --ignore-scripts && rm -rf .next/cache
# Next refreshes the prerendered pages on disk while running, under whatever user compose sets.
RUN chmod -R a+rwX .next

FROM node:18-bookworm-slim
WORKDIR /app
ARG WIR_ENV
ENV NODE_ENV=production WIR_ENV=$WIR_ENV PORT=3000
COPY --from=build /app ./
USER node
EXPOSE 3000
CMD ["node", "server.js", "--port=3000"]
