# Phase 9 — Implementation Report (Nginx, SSL, Monitoring) — update 2

Status: PARTIAL (code, tests and runbook done; nothing run on the VPS).

## Git (storefront, branch docker-migration; main untouched)
- Commits: b232c56, 9cba1a8, 7631e86, 1cf0aac (first delivery), 0fa87fd (review fixes), f45c923 (monitor.sh safe env parsing, latest).
- CI on 0fa87fd: all 5 jobs success, including image (published, scanned, smoke/E2E/ISR/cron scenarios passed).
- CI on f45c923: all 5 jobs success (quality, integration, mongo-compose, edge, image).

## Decisions applied
- DOMAIN=staging.saghatchi.ir, EXTRA_NAMES empty, CERTBOT_EMAIL=Persboy.dev@gmail.com, HSTS_MAX_AGE=0
- Alerts: journal only (no SMS/e-mail, no alert.env)
- saghatchi.ir and www.saghatchi.ir untouched until phase 14; no DNS change, no VPS command, no real certificate

## Review fixes (0fa87fd)
1. IMAGE_TAG: edge.sh up, cert-issue.sh, cert-renew.sh read the tag from /opt/storefront/state/current; missing/empty/invalid file -> clear error, no docker call.
2. Test with fake docker: scripts/ci/edge-scripts-test.sh (30 cases).
3. edge.env defaults updated; second `setup` never overwrites an existing edge.env.
4. preflight: DNS check for the staging name (expected 185.165.28.58), ufw handled without root, edge.env parsed with grep (never sourced); tree snapshot proves it changes nothing.

## Update 2: monitor.sh
- monitor.sh no longer `source`s edge.env; it uses edge-lib.sh (grep-based, allow-listed characters). A missing file is fine; an unsafe file becomes a failing `edge-env` check (alert) and production checks stay off.
- 5 new tests (monitor-test.sh 25/25): commands inside edge.env are not executed, DOMAIN/EDGE_MODE still read, unsafe file reported with exit 1, no production probes, missing file OK.

## Changed files
.github/workflows/ci.yml, CLAUDE.md, docs/PHASE9-EDGE-RUNBOOK.md, scripts/ci/edge-scripts-test.sh (new), scripts/ci/monitor-test.sh, scripts/vps/monitor.sh, scripts/vps/cert-issue.sh, scripts/vps/cert-renew.sh, scripts/vps/edge-lib.sh (new), scripts/vps/edge.sh

## Tests
- Lint, typecheck OK; unit 1150 pass / 3 skipped; build OK (local, Node 22); gitleaks (staged) clean
- edge scripts 30/30, nginx runtime 44/44 (local nginx 1.24), monitor/renew 25/25, ShellCheck OK
- CI edge job (includes real nginx + certbot images) success

## NOT VERIFIED
Real certificate issue/renewal, real alerts, image digest pin, monitor resource use on the VPS, images via the Arvan mirror on the VPS.
