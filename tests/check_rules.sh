#!/usr/bin/env bash
# Contrôle structurel des règles Suricata : action valide, msg, sid, rev, sid uniques.
set -euo pipefail
cd "$(dirname "$0")/.."
ERR=0
RULES="$(grep -hvE '^\s*(#|$)' suricata/*.rules)"
while IFS= read -r r; do
  echo "$r" | grep -Eq '^(alert|drop|reject|pass) ' || { echo "action invalide: $r"; ERR=1; }
  for k in 'msg:' 'sid:' 'rev:'; do
    echo "$r" | grep -q "$k" || { echo "$k manquant: $r"; ERR=1; }
  done
done <<< "$RULES"
DUP="$(echo "$RULES" | grep -oE 'sid:[0-9]+' | sort | uniq -d)"
[ -z "$DUP" ] || { echo "sid dupliqués: $DUP"; ERR=1; }
[ "$ERR" -eq 0 ] && echo "règles Suricata OK"
exit "$ERR"
