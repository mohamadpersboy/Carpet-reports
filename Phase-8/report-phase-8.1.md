# Phase 8.1 — fixes after review of phase 8 (cron and warm-up)

Branch `docker-migration`. Commits: 5542f63, (gitleaks fixes), 3a27a20. CI run on 3a27a20: all jobs green, including the new cron scenario, E2E, ISR and image publish.

## Done
- Jobs run inside the app container: `docker exec -i storefront-app node - <job> < run-cron.mjs`. No host Node, no secrets on the host.
- Shared flock; busy lock = "skipped" (exit 0, logged). Status files /var/lib/storefront/cron/<job>.status and <job>.last-success.
- OnFailure unit -> cron-failed.sh -> critical journal line + optional hook /opt/storefront/alert-hook.sh.
- Topup timer Persistent=true; notification timers Persistent=false on purpose.
- install-cron.sh (--dry-run, --uninstall, idempotent), ensure-secrets.sh (never prints values), warmup.sh called at the end of update.sh (failure = warning, no rollback).
- run-cron.mjs / warmup.mjs only talk to loopback.

## Evidence
- Unit: warm-up route 8 tests; scripts 25 tests (fake HTTP server and fake docker). Full suite 1150 pass / 3 skip. Lint, typecheck, build OK.
- Real Next runtime without Mongo: warm-up GET 405, public Host 404, no/wrong secret 401, right secret but DB down 503; cron no/wrong secret 401; scripts exit 1 with DB down; no secret in server log.
- systemd-analyze verify: units clean.
- CI scenario scripts/ci/cron-scenario.sh on real image + real Mongo replica set: each job twice through the real wrapper, status files, warm-up of 6 pages, second warm-up run, public Host 404, no secrets in container logs. Step result: success.
- Gitleaks false positive (shell variable in a curl header) fixed and recorded in .gitleaksignore.

## NOT VERIFIED
- Timers under real systemd on the VPS. Phase 8 exit gate (each job run once on the VPS) needs the owner to run it.
- Real SMS/e-mail alert (only the hook exists; phase 9, needs approval because of cost).
- Nginx must block /api/internal/* and /api/v1/cron/* from outside (phase 9).
