# Phase 9 — Implementation Report (Nginx, SSL, Monitoring) — update 1

Status: PARTIAL (code, tests and runbook done; nothing run on the VPS).

## Git (storefront, branch docker-migration; main untouched)
- Commits: b232c56, 9cba1a8, 7631e86, 1cf0aac (first delivery), 0fa87fd (review fixes, latest).
- CI on 0fa87fd: quality, integration, mongo-compose, edge = success; image job was still running when this report was written (NOT VERIFIED until it finishes).

## Decisions applied
- DOMAIN=staging.saghatchi.ir, EXTRA_NAMES empty, CERTBOT_EMAIL=Persboy.dev@gmail.com, HSTS_MAX_AGE=0
- Alerts: journal only (no SMS/e-mail, no alert.env)
- saghatchi.ir and www.saghatchi.ir untouched until phase 14; no DNS change, no VPS command, no real certificate

## Review fixes (0fa87fd)
1. IMAGE_TAG: edge.sh up, cert-issue.sh, cert-renew.sh read the tag from /opt/storefront/state/current; missing/empty/invalid file -> clear error, no docker call.
2. Test with fake docker: scripts/ci/edge-scripts-test.sh (30 cases).
3. edge.env defaults updated; second `setup` never overwrites an existing edge.env.
4. preflight: DNS check for the staging name (expected 185.165.28.58), ufw handled without root, edge.env parsed with grep (never sourced); tree snapshot proves it changes nothing.

## Changed files
.github/workflows/ci.yml, CLAUDE.md, docs/PHASE9-EDGE-RUNBOOK.md, scripts/ci/edge-scripts-test.sh (new), scripts/ci/monitor-test.sh, scripts/vps/cert-issue.sh, scripts/vps/cert-renew.sh, scripts/vps/edge-lib.sh (new), scripts/vps/edge.sh

## Tests
- Lint, typecheck OK; unit 1150 pass / 3 skipped; build OK (local, Node 22); gitleaks (staged) clean
- edge scripts 30/30, nginx runtime 44/44 (local nginx 1.24), monitor/renew 20/20, ShellCheck OK
- CI edge job (includes real nginx + certbot images) success

## NOT VERIFIED
Real certificate issue/renewal, real alerts, image digest pin, monitor resource use on the VPS, images via the Arvan mirror on the VPS, CI image job result for 0fa87fd. monitor.sh still `source`s edge.env (TODO).
