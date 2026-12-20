#!/usr/bin/env bash
# Déploie le LAB depuis un état propre. Idempotent.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/docker"
mkdir -p "$ROOT/results"
LOG="$ROOT/results/deploy-$(date +%Y%m%d-%H%M%S).log"
log() { echo "[deploy] $*" | tee -a "$LOG"; }

# 1. Secrets (jamais dans Git)
if [ ! -f .env ]; then
  printf "DB_NAME=dvwa\nDB_USER=dvwa\nDB_PASSWORD=%s\nDB_ROOT_PASSWORD=%s\n" \
    "$(openssl rand -hex 12)" "$(openssl rand -hex 12)" > .env
  log ".env genere"
fi
grep -q "^GRAFANA_ADMIN_PASSWORD=" .env || echo "GRAFANA_ADMIN_PASSWORD=$(openssl rand -hex 8)" >> .env
if [ ! -f ssh/admin ]; then
  mkdir -p ssh
  ssh-keygen -t ed25519 -N "" -C lab-admin -f ssh/admin >/dev/null
  log "cle SSH admin generee"
fi

# 2. Detection auto des interfaces (portable d'une machine a l'autre)
LAN_PARENT="$(ip -o -4 addr show | awk '$4 ~ /^10\.10\.10\./ {print $2; exit}')"
DMZ_PARENT="$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(enp|ens|eth)' | grep -v "^${LAN_PARENT}$" | head -1)"
if [ -z "$LAN_PARENT" ] || [ -z "$DMZ_PARENT" ]; then
  log "ERREUR: interfaces introuvables (LAN=$LAN_PARENT DMZ=$DMZ_PARENT). pfSense allume ? DHCP LAN OK ?"
  exit 1
fi
grep -q "^LAN_PARENT=" .env && sed -i "s/^LAN_PARENT=.*/LAN_PARENT=$LAN_PARENT/" .env || echo "LAN_PARENT=$LAN_PARENT" >> .env
grep -q "^DMZ_PARENT=" .env && sed -i "s/^DMZ_PARENT=.*/DMZ_PARENT=$DMZ_PARENT/" .env || echo "DMZ_PARENT=$DMZ_PARENT" >> .env
log "interfaces: LAN=$LAN_PARENT DMZ=$DMZ_PARENT"

# 3. Mode promiscuite (perdu au reboot d'Ubuntu)
for IF in "$LAN_PARENT" "$DMZ_PARENT"; do
  sudo ip link set "$IF" up promisc on
  log "$IF : UP + promisc"
done

# 4. Deploiement
docker compose up -d --remove-orphans 2>&1 | tee -a "$LOG"

# 5. Attente MariaDB
for _ in $(seq 1 30); do
  [ "$(docker inspect -f '{{.State.Health.Status}}' mariadb 2>/dev/null)" = "healthy" ] && break
  sleep 3
done
log "mariadb : $(docker inspect -f '{{.State.Health.Status}}' mariadb 2>/dev/null)"

# 6. Versions
docker compose images | tee -a "$LOG"
log "Termine. Etape suivante : ./scripts/validate.sh"
