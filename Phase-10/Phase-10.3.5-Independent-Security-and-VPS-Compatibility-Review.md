# Phase 10.3.5 — Independent Security Review & VPS Compatibility Assessment

**Status: PARTIAL — GitHub/code review and CI verification complete; exact VPS runtime confirmation pending.**  
**Operational status: NO VPS CHANGES. No units installed/enabled/restarted; no backup, upload, restore, or retention action executed.**

## 1. Scope

- Repository: `mohamadpersboy/storefront`
- Branch: `docker-migration`
- Reviewed commit: `677131f6c850d2da6d8ebe0368e723fe9b7ce577`
- `main` remains untouched.
- Reviewed Broker implementation, systemd Broker/socket units, backupctl and Watch units, static/integration tests, validation harness, install runbook, VPS migration master prompt, backup architecture and restore documentation.
- No product code or VPS configuration was changed in this review.

## 2. Verified GitHub and CI evidence

### Main CI

Workflow run [50650629604](https://github.com/mohamadpersboy/storefront/actions/runs/50650629604) completed successfully. All six jobs passed:

- integration
- mongo-compose
- backup-local
- quality
- edge
- image (including image scan, runtime smoke, E2E, ISR, cron/warm-up, and GHCR publication)

### Broker compatibility validation

Workflow run [50650629652](https://github.com/mohamadpersboy/storefront/actions/runs/50650629652) completed successfully on both matrix platforms:

| Platform | systemd | Broker result |
|---|---:|---|
| Ubuntu 22.04 | 249.11 | 54 PASS, 19 VERIFIED, 1 NOT VERIFIED, 0 FAIL |
| Ubuntu 24.04 | 255.4 | 54 PASS, 19 VERIFIED, 1 NOT VERIFIED, 0 FAIL |

The sole NOT VERIFIED item on each platform is LoadCredential for the Broker service itself; the Broker does not consume credentials. Actual backupctl LoadCredential delivery was exercised successfully.

Runtime evidence includes:
- `Accept=no` persistent socket activation and single Broker process.
- SO_PEERCRED checks and private socket permissions.
- Four-worker concurrency limit, timeout slot release, restart recovery, and a 960-connection burst without systemd trigger-limit exhaustion.
- Internal token bucket (32 connections/second, burst 64), socket backlog 64.
- Runtime hardening: NoNewPrivileges, ProtectSystem=strict, ProtectHome, PrivateTmp, PrivateDevices, empty capability bounding set, seccomp, AF_UNIX-only address family, MemoryMax=256M, TasksMax=32 and LimitNOFILE=64.
- Real Docker CLI, mongosh, mongodump and mongorestore --oplogReplay in the disposable runner.
- Real systemd backupctl run using synthetic credentials; both synthetic destinations independently verified.
- Restore into a fresh isolated MongoDB target, followed by independent collection/document/index/sample-document comparison.
- Fuzz corpus of 1,806 requests per platform; zero policy-oracle mismatches and no unexpected Docker executions.

### Environment separation

A14/A15 passed on both platforms:
- Staging identity could not connect to Production Broker; Production identity could not connect to Staging Broker.
- Cross-environment access to rclone configuration, MongoDB credentials and backup directories was denied.
- Each environment retained access to its own configuration and backup directory.

## 3. Independent security assessment

### PASS — controls verified in code and isolated runtime

1. Staging and Production use distinct service users/groups, Broker socket owners and peer UIDs.
2. Backupctl and Watch units run as the matching environment user.
3. Each unit's writable backup path is restricted to its own environment.
4. rclone configuration and MongoDB LoadCredential sources are environment-specific.
5. No backup service is added to the Docker group or granted sudo.
6. Broker accepts only exact allowlisted Docker argument vectors and fixed stdin templates.
7. MongoDB URI host set, replica set, auth source, path and permitted options are validated against root-owned unit configuration.
8. Client-controlled Docker context/environment values are not forwarded to the Docker CLI.
9. The Broker suppresses container inspect output, which could otherwise disclose container environment values.
10. Persistent Broker workers and connection rate are bounded; systemd's trigger limiter is not disabled.

### Residual security boundary

The Broker is a root process with access to the root-owned Docker socket. Docker access is effectively root-equivalent. The allowlist, peer identity check, strict request parser, URI restrictions, systemd sandbox and service-user isolation are therefore security-critical. The isolated tests are strong evidence, not a mathematical proof that every future input or dependency is safe.

### Operational NOT VERIFIED

- Actual ParsPack and Google Drive accounts, external upload and provider-specific rate limits.
- Real VPS installation, actual VPS socket activation and real scheduled jobs.
- Real Staging/Production backup and recovery.
- Independent private-key recovery and decryption of an operational archive.
- Real image restore from the external image archive.
- Actual VPS OS, systemd, Docker, cgroup mode, disk and current service state.

## 4. VPS compatibility target

The migration master prompt specifies **Ubuntu 22.04**. The Broker was tested on Ubuntu 22.04 / systemd 249.11 and Ubuntu 24.04 / systemd 255.4.

This does not yet establish the target VPS's actual OS release, systemd patch version, Docker daemon version, cgroup mode, installed Python/rclone/GPG versions, existing service state, or whether the Phase 10.3.4 users/directories are already present. Those facts must be read from the VPS before an installation plan can be marked compatible.

A single read-only VPS inventory is requested separately. It must not print environment variables, credentials, connection strings, rclone config contents, GPG private keys, or Docker container environment.

## 5. Documentation drift found

The current `docs/INFRASTRUCTURE-OPEN-ITEMS.md` and the opening status tables in `docs/PHASE10-BACKUP-ARCHITECTURE.md` contain older statements that image backup, remote upload/retry, or related modules are not implemented. Later sections and current code document those implementations.

The underlying operational risks remain open where real VPS execution or recovery evidence is missing. In particular:
- Image backup/restore from the actual external archive is NOT VERIFIED.
- Real external database backup/restore is NOT VERIFIED.
- Independent private-key recovery is NOT VERIFIED.
- Single-VPS-disk and Google Drive international-connectivity risks remain.

These stale summaries should be reconciled before treating the architecture document or risk register as the final operational status.

## 6. Installation readiness decision

**Broker code and isolated compatibility: PASS for the tested Ubuntu 22.04/24.04 matrix.**  
**Target VPS compatibility: NOT VERIFIED pending read-only inventory.**  
**Staging VPS installation: NOT APPROVED.**  
**Production installation: NOT APPROVED.**  
**Phase 10 overall: NOT COMPLETE.**

No installation, package installation, daemon reload, service enable/start/restart, backup, upload, restore, retention, or deletion is authorized by this review.

After the read-only VPS inventory, the next deliverable is a host-specific installation/rehearsal plan that accounts for existing units and paths, with Staging first and explicit approval before every operational change.
