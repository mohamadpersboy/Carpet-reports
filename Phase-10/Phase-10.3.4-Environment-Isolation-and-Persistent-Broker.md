# Phase 10.3.4 — Environment Isolation & Persistent Broker

**Status: COMPLETE — isolated validation passed on Ubuntu 22.04 and Ubuntu 24.04.**  
**Installation status: NOT INSTALLED; Staging VPS and Production remain untouched.**

## Scope and implementation

Storefront repository: `mohamadpersboy/storefront`  
Branch: `docker-migration`  
Final commit: `677131f6c850d2da6d8ebe0368e723fe9b7ce577`  
`main` was not modified.

### 1. Staging / Production identity isolation

- Replaced the shared service identity with two distinct users and groups:
  - `storefront-backup-staging`
  - `storefront-backup-production`
- The Broker socket owner, socket group, and `BROKER_CLIENT_USER` now match the corresponding environment identity.
- Staging and Production configuration trees are separate:
  - `/etc/storefront/staging/`
  - `/etc/storefront/production/`
- Each environment has its own `rclone.conf`, EnvironmentFiles, MongoDB LoadCredential source, backup directory, and GPG public-key home.
- Backup and Watch systemd units run under their environment-specific user. Their `ReadWritePaths` include only that environment's backup directory.
- The backup tools remain root-owned and read-only to the service identities. Neither backup identity is added to the Docker group or granted sudo.
- The operator-side restore harness now uses separate public-only backup and private restore GPG homes.

### 2. Persistent Broker and systemd lifecycle

- Replaced per-connection `Accept=yes` activation with a persistent `Accept=no` Broker process receiving the listening socket on FD 3.
- Socket backlog: 64.
- Maximum active Broker workers: 4. Excess concurrent connections are rejected.
- Internal token bucket: 32 connections/second, burst 64.
- The systemd trigger rate limiter was not disabled.
- Broker service uses `Restart=on-failure`, bounded start limits, and explicit lifecycle binding to both its socket and `docker.service`.
- Stopping/restarting the socket stops the old Broker process, so the next activation receives the new listening FD. Stopping Docker also stops the Broker; the next socket request can reactivate Docker and the Broker.
- Existing allowlist, fixed Docker child environment, strict request templates, MongoDB destination validation, timeouts, and systemd hardening remain in force.

## Isolated validation evidence

Workflow: [Broker validation run 50650629652](https://github.com/mohamadpersboy/storefront/actions/runs/50650629652)

The workflow ran on real GitHub-hosted Ubuntu environments with real systemd, Docker, MongoDB replica sets, MongoDB tools, GPG, and pinned rclone. Both environments used synthetic credentials and synthetic database content.

| Platform | systemd | Python | Result |
|---|---:|---:|---:|
| Ubuntu 22.04 | 249.11 | 3.10.12 | 54 PASS, 19 VERIFIED, 1 NOT VERIFIED, 0 FAIL |
| Ubuntu 24.04 | 255.4 | 3.12.3 | 54 PASS, 19 VERIFIED, 1 NOT VERIFIED, 0 FAIL |

Common test versions included Docker 28.0.4, MongoDB 8.0.4, mongosh 2.3.8, mongodump 100.11.0, and rclone 1.68.2.

### Group A — Docker policy and environment boundaries

- Real Docker CLI, mongosh, and mongodump requests succeeded through the Broker.
- Malicious commands and client-controlled Docker environment/context values were rejected or ignored.
- Production Broker rejected the Staging UID, and Staging Broker rejected the Production UID. Tests checked both normal socket-permission denial and the independent `SO_PEERCRED` check.
- Cross-environment file tests proved that neither identity could read the other environment's rclone configuration or MongoDB credential source, or write to the other backup directory. Each identity retained access to its own configuration and backup path.
- Production Broker accepted only its configured container and destination.
- Docker daemon stop/restart behavior was verified; an allowed request reactivated Docker through the declared systemd dependency.

### Group B — Persistent socket, worker limits, and burst handling

- `systemd-analyze verify` passed for the new service and socket units.
- `Accept=no`, private socket ownership/mode, and the persistent Broker PID were verified.
- Four held connections occupied the four worker slots; the fifth was rejected with code 126. Disconnect and header-timeout tests proved slots were released.
- Broker crash/restart and socket restart/stop/start tests passed.
- A 960-connection burst completed in approximately 0.03–0.04 seconds. The socket remained active, the Broker PID remained stable, and the service cgroup returned to one idle task. No systemd `trigger-limit-hit` occurred.
- A valid request succeeded after the burst.

### Group C — Runtime hardening

19 runtime properties were VERIFIED on each platform, including NoNewPrivileges, ProtectSystem, ProtectHome, PrivateTmp, PrivateDevices, empty capability bounding set, zero ambient capabilities, MemoryMax, TasksMax, LimitNOFILE, seccomp filtering, MemoryDenyWriteExecute, and AF_UNIX-only address families.

The one NOT VERIFIED item is `C-LoadCredential` for the Broker unit itself. The Broker does not consume credentials. Credential delivery to the actual backupctl service is tested and passed in Group D; this is intentionally classified as not applicable to the Broker, not as a failure.

### Group D — Real backupctl service and credentials

- A real `backupctl run` executed under systemd with the environment-specific service user, without Docker-group membership.
- Systemd LoadCredential delivered the synthetic MongoDB credential without exposing it in the process environment or to other users.
- The backup completed with SUCCESS and both synthetic destinations independently VERIFIED.
- Each simulated destination contained the five expected artifacts: SHA256SUMS, databases.json, manifest.json, mongo.archive.gz.gpg, and status.json.
- The archive was OpenPGP-encrypted to the pinned public key; plaintext was not published.
- Missing credentials and over-permissive secret files failed closed. The synthetic password was absent from the journal and backup/remote/unit files.

LoadCredential's platform-specific presentation was also observed:
- Ubuntu 22.04 / systemd 249 exposed `storefront-backup-staging:root 0400`; the service UID could read it directly.
- Ubuntu 24.04 / systemd 255 exposed `root:root 0440` with an ACL for the service UID; the private RuntimeDirectory copy was used.
- Both delivery paths passed the actual backupctl run.

### Group E — Restore and failure modes

- Real mongosh, mongodump, and mongorestore tools were used.
- Restore with `--oplogReplay` into a fresh isolated MongoDB target completed with PASS.
- An independent comparison confirmed collection names, document counts, index names, and a sample document matched the seed.
- Restore to a live target and a non-empty target was refused.
- A wrong MongoDB password propagated a non-zero failure without credential echo.
- When the source MongoDB was stopped, a new backup failed closed and did not publish a new SUCCESS.

### Group F — Seeded fuzz

On each platform:
- Seed: 10321
- Requests sent: 1806
- Policy-valid requests: 53
- Denied requests: 1753
- Oracle mismatches: 0
- Docker exec_create events: 43, exactly matching the 43 policy-valid exec requests (the other valid requests were inspect operations).
- Socket and persistent Broker remained healthy; a valid request succeeded after fuzzing.

## Main CI

Main CI run: [50650629604](https://github.com/mohamadpersboy/storefront/actions/runs/50650629604)

Verified successful jobs:
- `backup-local`: 131 Python tests passed; the legacy backup suite passed all 39 groups with 0 skipped.
- `quality`: ESLint, TypeScript typecheck, Vitest, Next.js build, and secret scan passed.
- `integration`, `mongo-compose`, and `edge` passed.

At the time this report was prepared, the separate `image` job was still running its image build/scan/smoke workflow. It is not part of the Phase 10.3.4 Broker validation result.

## Remaining boundaries and risks

- The Broker remains a privileged root process because access to the Docker daemon is root-equivalent. Its allowlist and request validation remain security-critical.
- ParsPack and Google Drive were represented by local rclone alias destinations in the isolated runner. Real provider accounts, real external uploads, and provider-specific 300 requests/minute behavior were not tested.
- Actual VPS installation, systemd activation on the VPS, real scheduled timers, alerts, and real Staging/Production backups or restores were not performed.
- The exact operating-system and systemd version of the target VPS still needs confirmation against the tested matrix.
- A successful synthetic restore is not a rehearsal of a real Staging or Production recovery.

## Final decision

Phase 10.3.4 implementation and isolated validation are complete. The two HIGH findings from Phase 10.3.3—shared Staging/Production identity and systemd 249 activation-rate exhaustion—are addressed by separate environment identities and the persistent bounded Broker architecture.

**Do not install on the Staging VPS or Production yet.** The next step is a final independent installation review and a VPS-OS compatibility/rehearsal plan. Any VPS installation, service enable/restart, real backup, upload, retention action, or restore requires separate explicit approval.
