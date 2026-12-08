# Phase 7.1 — fixes after review of phase 7 (ParsPack FTP media)

Branch `docker-migration`. Commits: f7ef039, 19e66f8, f3e2579. CI run on f3e2579: all jobs green (quality, integration, mongo-compose, image incl. E2E and ISR).

## Done
- Media cleanup after a successful DB change on replace/delete: Banner, Bank, Brand, Category (children too), Product (dropped images only), Notification (imageUrl + images inside HTML). Best-effort, never fails the admin action. Product delete stays soft.
- Upload rate limit: admin 60 / buyer (review image) 10 per 10 minutes, HTTP 429 + Retry-After.
- FTP: max 4 parallel connections, removing a missing file is not an error, bulk remove over one connection.
- Optional FTPS: FTP_SECURE=none|explicit (default none), FTP_TLS_REJECT_UNAUTHORIZED (default true). Probe: scripts/vps/ftp-probe.sh (read-only; writes only with --write-test).
- Orphan report: scripts/ops/media-orphans.mjs, dry-run by default; --apply deletes only unreferenced files older than N hours.
- Cloudinary removed from scripts/ci/runtime-smoke.sh.
- Decision: publicId field names are not renamed (recorded in CLAUDE.md).

## Evidence
- Unit: 1117 pass / 3 skip (also with CI value FTP_PUBLIC_BASE_URL). Lint, typecheck, build OK.
- Real FTP test (npm run test:ftp, local pyftpdlib): upload/readback, replace flow, missing-file delete, 12 parallel uploads, size cap. Plain FTP and explicit FTPS: self-signed cert rejected with validation on, accepted with it off; plain client fails against TLS-only server.
- ftp-probe.sh tested against local TLS and plain servers.

## Problems found and fixed on the way
1. Tests used a fixed media URL; CI uses another value. Fixed.
2. scripts/ is outside the Docker build context; a test imported it and the image build failed. Fixed.

## NOT VERIFIED
- Real ParsPack: login, FTP_ROOT_DIR vs document root, HTTPS fetch from media.saghatchi.ir, real FTPS support and certificate (run ftp-probe.sh on the VPS).
- media-orphans.mjs against real Mongo + FTP (only the logic is unit-tested).
- Browser UI.
