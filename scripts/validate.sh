#!/usr/bin/env bash
# Prouve objectivement l'état du LAB : PASS/FAIL par test + rapport dans results/.
# Code retour = nombre de FAIL.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/docker" || exit 1
mkdir -p "$ROOT/results"
REPORT="$ROOT/results/validate-$(date +%Y%m%d-%H%M%S).txt"
PROBE="nicolaka/netshoot:v0.13"
FAILS=0

# Sonde temporaire placée dans une zone avec une IP donnée
probe() { local net="$1" ip="$2"; shift 2; docker run --rm --network "$net" --ip "$ip" "$PROBE" "$@"; }

# run_test ID "description" ATTENDU(OPEN|BLOCKED) commande...
run_test() {
  local id="$1" desc="$2" expect="$3" got status; shift 3
  if "$@" >/dev/null 2>&1; then got="OPEN"; else got="BLOCKED"; fi
  if [ "$got" = "$expect" ]; then status="PASS"; else status="FAIL"; FAILS=$((FAILS+1)); fi
  printf "%-9s %-50s attendu=%-8s obtenu=%-8s %s\n" "$id" "$desc" "$expect" "$got" "$status" | tee -a "$REPORT"
}

echo "=== VALIDATE $(date '+%F %T') - commit $(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null) ===" | tee "$REPORT"

# Services
for c in nginx dvwa mariadb ssh; do
  run_test "SVC-$c" "conteneur $c en cours d'exécution" OPEN \
    sh -c "[ \"\$(docker inspect -f '{{.State.Running}}' $c)\" = true ]"
done

# SEC-03 : DMZ -> LAN limité au seul flux DVWA -> MariaDB:3306
run_test "TEST-03a" "DMZ (sonde) -> MariaDB 10.10.10.20:3306" BLOCKED \
  probe dmz_net 172.16.10.50 nc -z -w 3 10.10.10.20 3306
run_test "TEST-03b" "DMZ (sonde) -> SSH 10.10.10.22:2222" BLOCKED \
  probe dmz_net 172.16.10.50 nc -z -w 3 10.10.10.22 2222
# shellcheck disable=SC2016
run_test "TEST-03c" "DVWA -> MariaDB (seul flux DMZ->LAN autorisé)" OPEN \
  docker exec dvwa php -r '$m=@new mysqli(getenv("DB_SERVER"),getenv("DB_USERNAME"),getenv("DB_PASSWORD"),getenv("DB_DATABASE")); exit($m->connect_errno?1:0);'

# Accès légitimes depuis le LAN
run_test "TEST-06" "LAN (Ubuntu) -> Nginx /health via pfSense" OPEN \
  curl -sf -m 5 http://172.16.10.10/health
run_test "TEST-07" "LAN (sonde) -> SSH admin 10.10.10.22:2222" OPEN \
  probe lan_net 10.10.10.29 nc -z -w 3 10.10.10.22 2222

# SEC-04 : SSH par clé uniquement
run_test "TEST-08" "SSH : connexion par mot de passe désactivée" BLOCKED \
  docker exec ssh grep -Eq '^PasswordAuthentication yes' /config/sshd/sshd_config

# Hygiène du dépôt : aucun secret versionné
run_test "SEC-GIT" "docker/.env absent de Git" BLOCKED \
  git -C "$ROOT" ls-files --error-unmatch docker/.env

echo "=== RESULTAT : $FAILS FAIL ===" | tee -a "$REPORT"
echo "Rapport : $REPORT"
exit "$FAILS"
