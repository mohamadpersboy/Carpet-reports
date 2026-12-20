# Phase 10.3.5 — Independent Security Review & VPS Compatibility Assessment

**Status: COMPLETE — independent GitHub/code review and read-only VPS inventory completed.**  
**Readiness: NOT READY for installation; host-specific differences and operational prerequisites are documented below.**  
**Operational status: NO VPS CHANGES. No units installed/enabled/restarted; no backup, upload, restore, or retention action executed.**

## 1. Scope

- Repository: `mohamadpersboy/storefront`
- Branch: `docker-migration`
- Reviewed commit: `677131f6c850d2da6d8ebe0368e723fe9b7ce577`
- VPS deployed repository commit: `938e8996dcd2acb5c18d8e033536b62f24158ae3`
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
- Real Docker CLI, mongosh, mongodump and mongorestore --oplogReplay in the disposable runner. The recorded 10.3.4 validation environment used Docker 28.0.4; it did not validate the VPS's Docker 29.10.1.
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

## 4. VPS compatibility target and observed host

The migration master prompt specifies **Ubuntu 22.04**. The read-only VPS inventory confirms Ubuntu 22.04.5 LTS, x86_64, kernel 5.15.0-204-generic, systemd 249.11-0ubuntu3.23, and cgroup v2. Ubuntu/systemd/cgroup therefore match the tested Ubuntu 22.04/systemd 249 family.

### Host inventory (user-provided read-only command output)

| Item | VPS observation | Assessment |
|---|---|---|
| OS | Ubuntu 22.04.5 LTS | **PASS** — target release |
| Architecture / kernel | x86_64 / 5.15.0-204-generic | Recorded |
| systemd | 249.11-0ubuntu3.23 | **PASS** — same systemd release family tested |
| cgroup filesystem | cgroup2fs | **PASS** — cgroup v2 |
| Docker client/server | 29.10.1 / 29.10.1 | **NOT VERIFIED** — validation evidence used Docker 28.0.4; no host-version runtime test |
| Docker daemon | active; cgroup v2; overlayfs; AppArmor/seccomp/cgroupns | Recorded; broker integration on this exact daemon version remains unverified |
| Docker socket | mode 0660, root:docker | Compatible with root Broker access; service users must not be added to docker group |
| Python | 3.10.12 | Present |
| rclone | 1.76.1 | Present; CI pins 1.68.2, so exact deployed-version behavior is not covered by the pinned test |
| GnuPG | 2.2.27 | Present; operational key import/recovery remains unverified |
| Staging/Production service users | both absent | **NOT READY** — identities must be provisioned before installation |
| New backupctl/Broker units | all not-found | **NOT INSTALLED** |
| Legacy unit | `storefront-backup-staging.service` exists, inactive/dead, static | Legacy state; must be reconciled before any new service installation |
| New config/credential directories | `/etc/storefront/staging`, `production`, `credentials` absent | **NOT PROVISIONED** |
| New scripts | `backupctl.sh` and `broker/docker-broker.py` absent | **NOT DEPLOYED** |
| Existing backup paths | `/opt/storefront-staging/backups` root:root 0700; `/opt/storefront/backups` carpet-backup:carpet-backup 0700 | Existing ownership differs from Phase 10.3.4 target identities; any ownership change requires explicit approval |
| Installed legacy script | SHA-256 `54eb10258efd5b93474487e39cc3cf8871dba1fae42c483f38368ade5b87a12c` | Matches previously recorded legacy 10.1.5 script |
| Deployed repository | branch `docker-migration`, commit `938e899`, clean worktree | **BEHIND** current reviewed commit |
| Disk | 89G total, 15G used, 71G available, 17% used | No immediate disk-capacity warning from this snapshot |

### Repository version comparison

GitHub compare confirms the VPS commit `938e8996dcd2acb5c18d8e033536b62f24158ae3` is the merge-base of the reviewed branch commit `677131f6c850d2da6d8ebe0368e723fe9b7ce577`: the reviewed branch is **32 commits ahead, 0 commits behind** the VPS commit.

The 32-commit delta includes the backupctl modules, Docker Broker, environment-specific systemd units, install/runbook documentation, and Phase 10.3.4 environment isolation. This matches the VPS observations that the new scripts, users and units are absent. The VPS is therefore still at the pre-10.2/10.3 deployed baseline for these components; do not assume GitHub's current branch has been deployed.

### Host-specific readiness conclusion

- Ubuntu 22.04.5 + systemd 249.11 + cgroup v2: **PASS** against the tested target family.
- Docker 29.10.1: **NOT VERIFIED** against the 28.0.4 validation evidence.
- rclone 1.76.1: installed, but exact behavior is **NOT VERIFIED** by the CI workflow, which pins 1.68.2.
- Phase 10.3.4 service identities, scripts, configuration, credentials and Broker units: **NOT INSTALLED**.
- Existing legacy service and backup directory ownership: require a controlled migration plan.
- Overall VPS readiness: **NOT READY** for installation until version compatibility and the staged migration plan are resolved and approved.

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
**VPS OS/systemd/cgroup compatibility: PASS.**  
**VPS Docker 29.10.1 and installed rclone 1.76.1 compatibility: NOT VERIFIED.**  
**Phase 10.3.4 deployment on VPS: NOT INSTALLED.**  
**Staging VPS installation: NOT APPROVED.**  
**Production installation: NOT APPROVED.**  
**Phase 10 overall: NOT COMPLETE.**

No installation, package installation, daemon reload, service enable/start/restart, backup, upload, restore, retention, or deletion is authorized by this review.

Next, resolve the Docker/rclone version gap through a controlled compatibility validation and prepare a host-specific migration/rehearsal plan. Any actual VPS installation or operational action requires separate explicit approval, Staging first.
