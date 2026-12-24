# Node 15 only exists on Debian releases that no longer get updates, so take just Node from that
# image and run it on a supported Debian. Goes away with the Node upgrade (docs/AUDIT.md, step 4).
FROM node:15-buster-slim AS node

FROM debian:bookworm-slim

COPY --from=node /usr/local /usr/local

RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates graphicsmagick libstdc++6 \
  && rm -rf /var/lib/apt/lists/* \
  && useradd --create-home node

WORKDIR /babajka

COPY patches/ ./patches/
COPY package.json package-lock.json ./
# Some npm 7 versions skip `postinstall` on `npm ci`, so apply the patches explicitly.
RUN npm ci --only=production --ignore-scripts && npm run patch-package

# Mount points: the secret JSON, resized images, RSS feeds and audio.
RUN mkdir secrets images-cache static static/audio static/rss \
  && chown -R node:node images-cache static

COPY . .

ENV PORT=8080
USER node
EXPOSE 8080

# Plain `node` rather than `npm run`, so the app receives stop signals directly.
CMD ["node", "-r", "esm", "esm.js", "--secret-path=/babajka/secrets/secret.json", "--images-dir=/babajka/images-cache", "--static-dir=/babajka/static"]
