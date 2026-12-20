# Remediation scenario — SEC-03

## TEST
Run `./scripts/validate.sh` on a healthy baseline: 0 FAIL.

## GAP
Deliberate fault injection: the DMZ rule allowing DVWA to reach MariaDB is
widened to the **whole DMZ** (source = DMZ subnets instead of 172.16.10.11).
`validate.sh` -> **TEST-03a: FAIL** (DMZ probe 172.16.10.50 reaches MariaDB).

## EVIDENCE
Report `results/validate-*.txt` with TEST-03a FAIL + pfSense logs (packet
172.16.10.50 -> 10.10.10.20:3306 wrongly allowed).

## ANALYSIS
Least-privilege violation (SEC-03). Any compromised DMZ service other than DVWA
could reach the database on the LAN. Root cause: rule source too broad.

## FIX
DMZ rule source restored to 172.16.10.11 (DVWA only).

## COMMIT / PR
Issue #1 opened, branch `fix/sec-03-dmz-source`, PR with corrected config.xml.

## REDEPLOY
Config applied on pfSense (Apply Changes) and re-exported into the repo.

## RETEST
`validate.sh` -> **TEST-03a: PASS**.

## NON-REGRESSION
`validate.sh` (host) and `validate_wan.sh` (Kali): **0 FAIL** everywhere.
The fix broke nothing else.
