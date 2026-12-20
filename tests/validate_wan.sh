#!/usr/bin/env bash
# Tests côté WAN, à lancer depuis Kali (cibles : LAB uniquement).
set -uo pipefail
PF_WAN="${PF_WAN:-10.0.2.15}"
FAILS=0
REPORT="results-wan-$(date +%Y%m%d-%H%M%S).txt"

# Joindre les zones internes EN PASSANT par pfSense (sinon le test serait faux)
sudo ip route replace 10.10.10.0/24 via "$PF_WAN"
sudo ip route replace 172.16.10.0/24 via "$PF_WAN"

run_test() {
  local id="$1" desc="$2" expect="$3" got status; shift 3
  if "$@" >/dev/null 2>&1; then got="OPEN"; else got="BLOCKED"; fi
  if [ "$got" = "$expect" ]; then status="PASS"; else status="FAIL"; FAILS=$((FAILS+1)); fi
  printf "%-9s %-48s attendu=%-8s obtenu=%-8s %s\n" "$id" "$desc" "$expect" "$got" "$status" | tee -a "$REPORT"
}

echo "=== VALIDATE WAN $(date '+%F %T') - pfSense WAN=$PF_WAN ===" | tee "$REPORT"

# SEC-01 : le WAN n'initie aucune connexion vers le LAN
run_test "TEST-01a" "WAN -> MariaDB 10.10.10.20:3306" BLOCKED nc -z -w 3 10.10.10.20 3306
run_test "TEST-01b" "WAN -> SSH admin 10.10.10.22:2222" BLOCKED nc -z -w 3 10.10.10.22 2222
run_test "TEST-01c" "WAN -> DVWA en direct 172.16.10.11:80" BLOCKED nc -z -w 3 172.16.10.11 80

# SEC-02 : seuls les services publiés sont accessibles
OPEN_PORTS="$(nmap -Pn -p1-1024 --open -oG - "$PF_WAN" | grep -oE '[0-9]+/open' | cut -d/ -f1 | paste -sd, -)"
run_test "TEST-02a" "Ports ouverts sur le WAN = 80 seul (vu: ${OPEN_PORTS:-aucun})" OPEN test "$OPEN_PORTS" = "80"
run_test "TEST-02b" "Service publié joignable (http://$PF_WAN/health)" OPEN curl -sf -m 5 "http://$PF_WAN/health"

echo "=== RESULTAT : $FAILS FAIL ===" | tee -a "$REPORT"
exit "$FAILS"
