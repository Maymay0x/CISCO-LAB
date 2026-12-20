#!/usr/bin/env bash
# Remet le LAB dans un état connu : supprime conteneurs + volumes (base de données), puis redéploie.
# Conservés : docker/.env et la clé SSH (état initial documenté).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/docker"
echo "[reset] suppression des conteneurs et des volumes..."
docker compose down -v --remove-orphans
echo "[reset] redéploiement..."
"$ROOT/scripts/deploy.sh"
