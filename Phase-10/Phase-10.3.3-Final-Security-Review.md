# Phase 10.3.3 — Final Security Review & VPS Compatibility Assessment

**Date:** 2026-12-20  
**Repository:** `mohamadpersboy/storefront`  
**Working branch:** `docker-migration`  
**Starting commit:** `4db68085ae4cbb7a2fe3c4d487091b69eed78845` (Phase 10.3.2)  
**Latest review commit:** `d8079e6bb9835c48ba48e309d9333fb2096a5b1f`  
**Decision:** **NOT READY for Staging VPS or Production installation.**

## 1. Scope and safety

This review independently inspected the current Broker implementation, its systemd socket/service units, backupctl service units, validation harness, and existing tests. The disposable GitHub-hosted runners used real Docker, real systemd, and real MongoDB replica sets containing synthetic data and credentials.

No VPS, Staging deployment, Production service, real remote storage account, real backup, or real restore was touched. No production Broker code or systemd installation unit was changed. Only the validation harness and its GitHub Actions workflow were updated on `docker-migration`.

## 2. Commits and workflow

The following changes were made on `docker-migration`:

| Commit | Change |
|---|---|
| `c2b1b7b641f96ebaef59fb712a829990d5e83d5c` | Explicitly records whether the shared service UID can reach the Production Broker socket. |
| `905a04a603416b4d3e0622b0aa9f22b40359b230` | Runs isolated validation on Ubuntu 22.04 and 24.04. |
| `429c4c424fd06e08f94421ce56a936bcfae16bcc` | Adds filesystem cross-environment probe, fixes an unrelated systemd warning false-positive, tests a disposable trigger-limit mitigation, and extends seeded fuzzing to 180 seconds. |
| `d8079e6bb9835c48ba48e309d9333fb2096a5b1f` | Labels the workflow as Phase 10.3.3. |

GitHub Actions validation run: `50647121560`.  
Main CI run: `50647121528`.

## 3. Runtime environments

| Component | Ubuntu 22.04 | Ubuntu 24.04 |
|---|---|---|
| systemd | 249.11 | 255.4 |
| Docker | 28.0.4 | 28.0.4 |
| Python | 3.10.12 | 3.12.3 |
| MongoDB | 8.0.4 | 8.0.4 |
| mongosh | 2.3.8 | 2.3.8 |
| mongodump | 100.11.0 | 100.11.0 |
| rclone | 1.68.2 | 1.68.2 |
| GnuPG | 2.2.27 | 2.4.4 |

Both environments used two separate authenticated MongoDB replica sets and synthetic credentials. Restore tests used an isolated disposable MongoDB container.

## 4. Validation summary

| Environment | PASS | VERIFIED | FAIL | NOT VERIFIED |
|---|---:|---:|---:|---:|
| Ubuntu 22.04 / systemd 249 | 52 | 22 | 1 | 1 |
| Ubuntu 24.04 / systemd 255 | 52 | 23 | 0 | 1 |

The sole Ubuntu 22.04 failure is the default systemd socket trigger-rate-limit behavior documented in Finding SEC-02. The unrelated `snapd.service` warning initially surfaced by `systemd-analyze verify` was correctly excluded from Broker-unit diagnostics; the Broker units themselves verified successfully.

The one NOT VERIFIED item on each platform is `C-LoadCredential` for the Broker unit itself. The Broker does not consume a credential. The backupctl service's actual `LoadCredential` path was tested successfully in group D.

## 5. Security findings

### SEC-01 — Shared UID defeats Staging/Production isolation

**Severity: HIGH**  
**Status: CONFIRMED — runtime reproduced on Ubuntu 22.04 and 24.04.**

Both backupctl services run as `storefront-backup:storefront-backup`. Both Broker sockets use `SocketUser=storefront-backup` and `SocketMode=0600`. Both Broker service templates set `BROKER_CLIENT_USER=storefront-backup`. The Broker's `peer_ok()` checks only whether the peer UID equals the configured UID.

Consequently, a process running as the Staging service identity can connect to the Production Broker socket. Runtime probe A14 reproduced this: the Staging service UID successfully executed an allowlisted request through the Production socket.

The filesystem probe A15 also confirmed that the same UID can read the shared `/etc/storefront/rclone.conf` and write to `/opt/storefront/backups`, the Production backup directory. Both backupctl service units additionally grant `ReadWritePaths` to both Production and Staging backup directories.

This is not environment isolation. A compromise of the shared backup identity has cross-environment reach, including access to the Production Broker interface, Production backup files, and the shared rclone configuration path. The exact remote-storage impact depends on the credentials configured in that file, but the access boundary itself is already broken.

**Required architectural correction (not implemented in this phase):**
- Use distinct service users and groups for Staging and Production.
- Set each socket's owner and each Broker's `BROKER_CLIENT_USER` to the corresponding environment-specific user.
- Run each backupctl service under its own environment-specific user.
- Give each service access only to its own backup directory.
- Use separate rclone configuration/credentials and separate per-environment secret files.
- Keep the Production credential source root-owned and inaccessible to the Staging identity.
- Add a negative integration test proving the Staging UID cannot connect to the Production socket, read Production backup files, or read Production remote credentials.

### SEC-02 — systemd 249 can permanently disable the Broker socket after a connection burst

**Severity: HIGH**  
**Status: CONFIRMED on Ubuntu 22.04 / systemd 249; NOT reproduced on Ubuntu 24.04 / systemd 255.**

The default socket has the systemd trigger limit of 200 activations per 2 seconds.

On systemd 249, a burst of 960 local connections from the authorised backup UID resulted in:
- 315 connections accepted and 645 refused;
- the socket entered `ActiveState=failed`;
- `Result=trigger-limit-hit`;
- manual `systemctl reset-failed` and restart were required before the Broker became usable again.

On systemd 255, the same burst accepted all 960 connections and the socket remained active.

A test-only drop-in setting `TriggerLimitIntervalSec=0`, while retaining `MaxConnections=4`, accepted the 960-connection burst on both versions and kept the socket active. This was an experiment on disposable runners only; no repository systemd unit was changed.

**Important:** disabling the trigger limiter removes a systemd-level activation-rate guard and is not approved as a production fix. The test proves a possible mitigation, not that unlimited activation is safe. A production solution must balance protection against process-activation storms with avoiding a permanent socket failure. Options requiring further design include a carefully bounded policy plus recovery behavior, or replacing per-connection activation with a persistent Broker service that enforces a bounded worker pool and request rate internally.

Until a production-safe policy is selected and tested on systemd 249, Ubuntu 22.04 compatibility is not accepted.

### SEC-03 — No allowlist or URI-policy bypass found in the tested corpus

**Severity: Informational / residual risk remains**  
**Status: NOT REPRODUCED in the executed tests.**

The review inspected `allowed()`, `stdin_ok()`, `uri_ok()`, `parse_hosts()`, `peer_ok()`, request framing, timeout handling, fixed Docker environment construction, and subprocess invocation.

Seeded fuzzing used seed `10321` for 180 seconds per platform:
- Ubuntu 22.04: 1,335 requests; 36 policy-valid and 1,299 denied; zero oracle mismatches.
- Ubuntu 24.04: 1,806 requests; 51 policy-valid and 1,755 denied; zero oracle mismatches.

The Docker event oracle matched policy-valid execution requests. The Broker socket remained active after fuzzing, no Broker instances remained, and a valid request succeeded afterward.

This is useful evidence, not proof against all possible inputs or implementation defects. The Broker remains a privileged boundary because its root-owned process can access the Docker daemon.

## 6. systemd behavior and compatibility

### Socket activation and hardening

On both versions, runtime tests verified:
- `Accept=yes` and one Broker process per connection;
- `SO_PEERCRED` acceptance/rejection behavior;
- `MaxConnections=4` and refusal of the fifth concurrent connection;
- timeout slot release, process crash recovery, socket restart/stop/start;
- runtime application of `NoNewPrivileges`, `ProtectSystem`, `ProtectHome`, `PrivateTmp`, `PrivateDevices`, `CapabilityBoundingSet`, `MemoryMax`, `TasksMax`, `LimitNOFILE`, `SystemCallFilter`, `MemoryDenyWriteExecute`, and `RestrictAddressFamilies`.

The hardening properties did not prevent the real Docker CLI, mongosh, or mongodump operations used by the validation suite.

### LoadCredential

The real backupctl service completed under systemd with `LoadCredential` on both systemd versions. The credential was not exposed as an environment variable, was absent from the Journal and backup artifacts, and the service failed closed when the credential was missing.

The observed credential ownership differs by systemd version:
- systemd 249: `storefront-backup:root 0400`;
- systemd 255: `root:root 0440` with an ACL for the service user.

The existing private RuntimeDirectory copy handled both observed forms.

### Requires versus Wants

The current Broker template uses `Requires=docker.service` and `After=docker.service`. Runtime test A11 confirmed that a Broker request reactivates a stopped Docker daemon (approximately 0.8–1.2 seconds on the runners).

Changing `Requires` to `Wants` would **not** prevent Docker from being started: `Wants` also pulls the dependency into the start transaction, but has weaker failure semantics. If automatic Docker startup is intended, `Requires` is the stronger fail-closed choice. If an intentionally stopped Docker daemon must remain stopped, the design must remove both `Requires` and `Wants` and explicitly account for Docker socket activation; changing to `Wants` alone is not a solution.

## 7. Real MongoDB and backup mechanics

The disposable runtime validation successfully exercised:
- real `mongosh`, `mongodump`, and `mongorestore --oplogReplay` through the Broker;
- a real backupctl service run under systemd and `LoadCredential`;
- synthetic encrypted backup artifacts written to local rclone alias backends;
- independent comparison of restored collections, document counts, index names, and a sample document;
- refusal to restore into a live or non-empty target;
- propagation of an incorrect-password failure;
- fail-closed behavior when MongoDB was unavailable, without creating a new SUCCESS result.

The two local rclone alias backends are test fixtures. These tests do **not** verify real ParsPack or Google Drive accounts, their production credentials, external upload reliability, or the real 300-requests/minute provider limit.

## 8. Requires/Wants and remaining risks

The following remain outside the verified scope:
- actual VPS filesystem ownership, installed unit state, and deployed commit;
- real ParsPack and Google Drive authentication and transfer behavior;
- actual VPS timers and alert delivery;
- a sustained, adversarial load test beyond the bounded seeded fuzz and 960-connection burst;
- a formal third-party penetration test;
- cross-reading another active systemd unit's runtime credential directory by a process with the shared UID.

The last item is not needed to establish SEC-01: Broker socket access and Production backup-directory access were already reproduced. It should nevertheless be tested after environment-specific service identities are introduced.

## 9. Final decision

**NOT READY for VPS installation. Do not install or enable the Broker on Staging VPS or Production.**

Blocking items:
1. SEC-01: separate Staging and Production identities, sockets, backup paths, and rclone credentials.
2. SEC-02: choose and validate a safe systemd 249 trigger-limit/recovery strategy without simply removing a resource-protection mechanism.
3. Re-run the isolated compatibility and security gates after those changes.

No product Broker code or installation units were changed in Phase 10.3.3. Any implementation of the required architectural corrections must be a separately approved phase. No VPS or Production action is authorised by this report.
