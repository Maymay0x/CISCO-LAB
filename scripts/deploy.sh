#!/usr/bin/env bash
# Déploie le LAB depuis un état propre. Idempotent : relançable sans effet de bord.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/docker"
mkdir -p "$ROOT/results"
LOG="$ROOT/results/deploy-$(date +%Y%m%d-%H%M%S).log"
log() { echo "[deploy] $*" | tee -a "$LOG"; }

# 1. Secrets : générés s'ils n'existent pas (jamais dans Git)
if [ ! -f .env ]; then
  printf "DB_NAME=dvwa\nDB_USER=dvwa\nDB_PASSWORD=%s\nDB_ROOT_PASSWORD=%s\n" \
    "$(openssl rand -hex 12)" "$(openssl rand -hex 12)" > .env
  log ".env généré"
else
  log ".env déjà présent (réutilisé)"
fi
if [ ! -f ssh/admin ]; then
  mkdir -p ssh
  ssh-keygen -t ed25519 -N "" -C lab-admin -f ssh/admin >/dev/null
  log "clé SSH admin générée"
else
  log "clé SSH déjà présente (réutilisée)"
fi

grep -q "^GRAFANA_ADMIN_PASSWORD=" .env || echo "GRAFANA_ADMIN_PASSWORD=$(openssl rand -hex 8)" >> .env
# 2. Mode promiscuité (perdu à chaque redémarrage d'Ubuntu)
for IF in enp0s3 enp0s8; do
  sudo ip link set "$IF" up promisc on
  log "$IF : UP + promisc"
done

# 3. Démarrage des services
docker compose up -d --remove-orphans 2>&1 | tee -a "$LOG"

# 4. Attente de MariaDB
for _ in $(seq 1 30); do
  [ "$(docker inspect -f '{{.State.Health.Status}}' mariadb)" = "healthy" ] && break
  sleep 3
done
log "mariadb : $(docker inspect -f '{{.State.Health.Status}}' mariadb)"

# 5. Traçabilité des versions
docker compose images | tee -a "$LOG"
log "Terminé. Étape suivante : ./scripts/validate.sh"
