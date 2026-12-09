# Phase 9 — Implementation Report (Nginx, SSL, Monitoring)

Status: PARTIAL (code, tests and runbook done; nothing run on the VPS).

- Branch: docker-migration. SHA before: e3be77a. Commits: b232c56, 9cba1a8, 7631e86, 1cf0aac (pushed; main untouched).
- CI on 1cf0aac: quality, integration, mongo-compose, edge, image all success.
- Local: lint, typecheck OK; 1150 unit tests pass (3 skipped); build OK; gitleaks (staged) clean.
- Tests: nginx runtime 44/44 (local nginx 1.24), monitor/renew logic 20/20, ShellCheck OK, edge compose job (real nginx + certbot images) green in CI.
- Architecture: nginx-unprivileged + certbot in compose profile `edge`; nginx on `default` network only; no host network, no Docker socket; upstream `app:3000` via Docker DNS; media stays on ParsPack (no /media proxy).
- Docker-published ports bypass UFW: starting nginx opens 80/443.
- Runbook: docs/PHASE9-EDGE-RUNBOOK.md in the storefront repo.

## NOT VERIFIED
- Real certificate issue/renewal (needs DNS + Let's Encrypt)
- Real alerts / SMS
- Image digest pin (read from RepoDigests on the VPS)
- Monitor resource use on the VPS
- Behaviour of the images through the Arvan mirror on the VPS

## Open decisions
1. Test name (proposal: staging.saghatchi.ir A record to the VPS IP)
2. CERTBOT_EMAIL
3. Alert channel (SMS costs money)
4. NEXT_PUBLIC_APP_URL must become the final https URL and the image rebuilt

## First VPS command (preflight, opens no port)
cd /opt/storefront/repo && sudo git pull --ff-only origin docker-migration && sudo bash scripts/vps/edge.sh preflight
