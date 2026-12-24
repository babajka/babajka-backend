#!/usr/bin/env bash
# Runs on the VM. Switches one app to an image tag, and back again if it doesn't become healthy.
#   /srv/wir/deploy.sh backend|frontend <tag>
# To roll back, deploy the previous tag (deploy.log lists them).
set -euo pipefail
cd "$(dirname "$0")"

APP=${1:-}
TAG=${2:-}
[[ $APP =~ ^(backend|frontend)$ && $TAG =~ ^[A-Za-z0-9_.-]+$ ]] || {
  echo "Usage: $0 backend|frontend <tag>" >&2
  exit 1
}

VAR=${APP^^}_TAG
PREVIOUS=$(sed -n "s/^$VAR=//p" .env)
set_tag() { sed -i "s/^$VAR=.*/$VAR=$1/" .env; }
start() { docker compose up -d --no-deps --wait --wait-timeout 120 "$APP"; }
# compose refuses to run while the other app has no tag yet, which is normal on a new VM.
export BACKEND_TAG FRONTEND_TAG
BACKEND_TAG=$(sed -n 's/^BACKEND_TAG=//p' .env)
FRONTEND_TAG=$(sed -n 's/^FRONTEND_TAG=//p' .env)
: "${BACKEND_TAG:=none}" "${FRONTEND_TAG:=none}"
declare "$VAR=$TAG"

docker compose pull "$APP"
if start; then
  set_tag "$TAG"
  echo "$(date -u +%FT%TZ) $APP $TAG (was: ${PREVIOUS:-none})" | tee -a deploy.log
  docker image prune -af --filter 'until=336h' >/dev/null
else
  docker compose logs --tail 50 "$APP" >&2 || true
  if [[ -n $PREVIOUS ]]; then
    echo "$APP $TAG is unhealthy. Going back to $PREVIOUS." >&2
    declare "$VAR=$PREVIOUS"
    start
  fi
  exit 1
fi
