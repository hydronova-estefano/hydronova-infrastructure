#!/usr/bin/env bash
set -Eeuo pipefail

INFRA_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_DIR="$(dirname "$INFRA_DIR")"
COMPOSE_FILE="$INFRA_DIR/docker-compose.vps.yml"
ENV_FILE="$DEPLOY_DIR/.env"

REPOSITORIES=(
  "$DEPLOY_DIR/hydronova-device-service"
  "$DEPLOY_DIR/hydronova-telemetry-service"
  "$DEPLOY_DIR/hydronova-api-gateway"
  "$DEPLOY_DIR/hydronova-telemetry-worker"
  "$INFRA_DIR"
)

if ! command -v docker >/dev/null 2>&1; then
  echo "Error: Docker is not installed or not available in PATH."
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  echo "Error: Docker Compose v2 is not available."
  exit 1
fi

if [[ ! -f "$COMPOSE_FILE" ]]; then
  echo "Error: missing VPS Compose file at $COMPOSE_FILE"
  exit 1
fi

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Error: missing deployment environment file at $ENV_FILE"
  echo "Keep the real .env in the parent prod directory, outside Git."
  exit 1
fi

echo "Configuring SSH remotes and checking repositories..."
for repo in "${REPOSITORIES[@]}"; do
  if [[ ! -e "$repo/.git" ]]; then
    echo "Error: expected Git repository is missing at $repo"
    exit 1
  fi

  if ! git -C "$repo" remote get-url origin >/dev/null 2>&1; then
    echo "Error: origin remote is missing for $repo"
    exit 1
  fi

  repo_name="$(basename "$repo")"
  ssh_url="git@github.com:hydronova-estefano/$repo_name.git"
  git -C "$repo" remote set-url origin "$ssh_url"
  echo "-> $repo_name uses GitHub SSH"

  if [[ "$repo" == "$INFRA_DIR" ]]; then
    # The VPS may keep its hand-edited local Compose file. This deploy uses
    # docker-compose.vps.yml, so that one local file is allowed to stay dirty.
    dirty="$(git -C "$repo" status --porcelain --untracked-files=no -- . ':(exclude)docker-compose.local.yml')"
  else
    dirty="$(git -C "$repo" status --porcelain --untracked-files=no)"
  fi

  if [[ -n "$dirty" ]]; then
    echo "Error: tracked local changes were found in $repo"
    echo "Commit or back up those changes before deployment."
    exit 1
  fi

  if ! git -C "$repo" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' >/dev/null 2>&1; then
    echo "Error: no upstream branch is configured for $repo"
    exit 1
  fi
done

echo
echo "Pulling the configured upstream branches..."
for repo in "${REPOSITORIES[@]}"; do
  echo "-> $(basename "$repo")"
  git -C "$repo" pull --ff-only
done

COMPOSE=(
  docker compose
  --project-name prod
  --project-directory "$INFRA_DIR"
  --env-file "$ENV_FILE"
  --file "$COMPOSE_FILE"
)

echo
echo "Checking Compose configuration..."
"${COMPOSE[@]}" config --quiet

echo
echo "Building backend services..."
"${COMPOSE[@]}" build \
  device-service \
  telemetry-service \
  api-gateway \
  worker-telemetry-aggregator

echo
echo "Pulling runtime images..."
"${COMPOSE[@]}" pull postgres caddy

echo
echo "Starting updated services..."
"${COMPOSE[@]}" up -d --no-build --remove-orphans \
  postgres \
  device-service \
  telemetry-service \
  api-gateway \
  worker-telemetry-aggregator \
  caddy

echo
echo "Current service status:"
"${COMPOSE[@]}" ps

echo
echo "Deployment finished. No Compose volumes were removed."
