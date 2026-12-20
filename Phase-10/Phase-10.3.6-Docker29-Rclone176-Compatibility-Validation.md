# Phase 10.3.6 — Docker 29.10.1 & rclone 1.76.1 Runtime Compatibility Validation

**Status: PASS WITH HOST-PARITY LIMITATIONS**  
**CI result: SUCCESS — 54 PASS, 19 VERIFIED, 1 NOT VERIFIED, 0 FAIL.**  
**Operational status: NO VPS CHANGES. No installation, service action, backup, upload, restore, retention, or deletion was performed on the VPS.**

## 1. Objective

Validate the exact Docker and rclone versions observed on the VPS against the Phase 10.3.4 Backup Docker Broker and backupctl flows. The validation ran only on a disposable GitHub-hosted Ubuntu 22.04 runner, with synthetic credentials, synthetic MongoDB data, and local alias remotes. It did not connect to the VPS, ParsPack, or Google Drive.

## 2. Source and execution

- Repository: `mohamadpersboy/storefront`
- Source branch: `phase-10.3.6-runtime-compat` (created from `docker-migration`)
- Workflow file: `.github/workflows/phase-10.3.6-runtime-compat.yml`
- Workflow commit: `9fc67baaee41dd3dfa027842f8eaacee88b5b60a`
- Workflow run: [50657581461](https://github.com/mohamadpersboy/storefront/actions/runs/50657581461)
- Job: Ubuntu 22.04 / Docker 29.10.1 / rclone 1.76.1
- All workflow steps completed successfully.
- The change adds only a dedicated validation workflow. No Broker, backupctl, application, or deployment code was modified. `main` and `docker-migration` were not changed or merged.

## 3. Exact runtime versions observed in the successful runner

| Component | Runtime value | Result |
|---|---|---|
| OS | Ubuntu 22.04.5 LTS | PASS |
| systemd | 249.11-0ubuntu3.23 | PASS — matches VPS systemd family |
| Docker client/server | 29.10.1 / 29.10.1, build c48360f | PASS — exact VPS version |
| Docker cgroup | v2 | PASS — matches VPS |
| Docker storage driver | overlay2 | Different from VPS; see limitations |
| Python | 3.10.12 | PASS — matches VPS |
| rclone | 1.76.1 | PASS — exact VPS version |
| GnuPG | 2.2.27 | PASS — matches VPS |
| MongoDB image | mongo:8.0.4 | Real MongoDB in disposable runner |
| mongosh | 2.3.8 | Real client |
| mongodump | 100.11.0 | Real database tool |
| Kernel | 6.8.0-1077-azure | Different from VPS kernel 5.15.0-204-generic |

Docker Engine and CLI were installed from the official Docker Ubuntu repository using the exact Jammy package version `5:29.10.1-1~ubuntu.22.04~jammy`. rclone 1.76.1 was installed from its release archive after SHA-256 verification (`76e009a1d5d9325eeec3f9e0f6140c48f7b06a8cc66cec4d8ce8f1024ffa6c31`).

Runner Docker info reported cgroup v2, storage driver `overlay2`, and AppArmor/seccomp/cgroupns. The VPS inventory reported cgroup v2 and storage driver `overlayfs`. Therefore, this validates the exact Docker release and Broker interactions on the tested runner, but does not establish identical behavior under the VPS kernel and storage driver.

## 4. Validation results

### A — Real Docker CLI and Broker policy

**PASS.** Real Docker CLI, real MongoDB containers, mongosh and mongodump were exercised through the Broker.

- Valid mongodump version, Mongo inventory and compressed archive requests succeeded.
- The archive response was a real gzip stream.
- Malicious/unallowlisted Docker arguments were rejected with exit code 126; Docker recorded zero events for the negative corpus.
- Staging Broker rejected Production and foreign Mongo destinations.
- A14/A15 cross-environment Broker, config, credential and backup-directory isolation passed.
- Client-controlled Docker context/environment did not redirect Broker execution.
- Container environment sentinel data was not disclosed to the client.
- Docker daemon-down behavior failed fast; recovery after daemon restart passed.

**Operational observation:** a Broker request can reactivate `docker.service` when the daemon was stopped. This was observed with the current `BindsTo=docker.service` relationship. It is not a test failure, but must be explicitly considered in the VPS operations/runbook: stopping Docker may not keep it stopped if an enabled Broker socket receives a request.

### B — Persistent systemd socket activation

**PASS / VERIFIED.**

- `Accept=no`, private socket permissions and one persistent Broker process.
- SO_PEERCRED authorization and rejection of other unprivileged identities.
- Four-worker cap; fifth connection rejected; disconnect and timeout release worker capacity.
- Broker crash/restart and socket stop/start recovery.
- A 960-connection burst completed without systemd trigger-limit exhaustion; the service PID remained stable and a subsequent valid request succeeded.

### C — systemd hardening

**VERIFIED.** Runtime evidence confirmed NoNewPrivileges, ProtectSystem=strict, ProtectHome, PrivateTmp, PrivateDevices, empty capability bounding set, seccomp filtering, AF_UNIX-only address families, MemoryDenyWriteExecute, MemoryMax=256M, TasksMax=32 and LimitNOFILE=64. Real mongosh/mongodump operations continued to work under the sandbox.

The sole NOT VERIFIED result is `C-LoadCredential` for the Broker service itself. The Broker does not consume credentials, so this check is not applicable to that process. Actual `LoadCredential` delivery to the backupctl service was tested successfully in group D.

### D — backupctl and rclone 1.76.1

**PASS.**

- A real systemd backupctl Staging service run completed successfully with LoadCredential and without Docker-group membership.
- rclone 1.76.1 completed transfers and independent verification against two synthetic local alias remotes.
- Overall status was SUCCESS; both synthetic destinations independently reported VERIFIED.
- Each destination contained all five expected artifacts: SHA256SUMS, databases.json, manifest.json, mongo.archive.gz.gpg and status.json.
- The archive was verified as OpenPGP-encrypted to the synthetic test key; plaintext was not present.
- Credential access restrictions, missing credential failure, unsafe permissions rejection and absence of the synthetic password from journal/backup paths passed.

**Important limitation:** these were local alias remotes, not actual ParsPack S3 or Google Drive accounts. This verifies rclone 1.76.1 local transfer/verification behavior, not provider authentication, provider API compatibility, rate limits, or external uploads.

### E — Real MongoDB backup and isolated restore

**PASS.**

- Real mongodump archive creation and real mongorestore with oplog replay.
- Backup was restored to a fresh isolated MongoDB container.
- Independent comparison confirmed three seeded collections, six documents, expected indexes and sample document content.
- Restore to a live/non-isolated target was refused.
- A second restore into a non-empty target was refused.
- Wrong MongoDB credentials failed closed without echoing the real synthetic credential.
- MongoDB-down backup attempt failed and did not create a new SUCCESS result.

This is a synthetic-data rehearsal on a disposable runner, not a restore of the VPS's actual backup.

### F — Broker fuzz and post-fuzz health

**PASS.**

- 1,806 seeded requests processed in 106 seconds.
- 52 requests were policy-valid; 1,754 were denied.
- Zero policy-oracle mismatches.
- Exactly 42 Docker exec events occurred for the 42 policy-valid exec requests; no unexpected Docker execution.
- Broker socket remained active, persistent service remained healthy with one task, and a valid request succeeded after fuzzing.

## 5. Consolidated result

| Group | Result |
|---|---|
| Runtime installation and exact version checks | PASS |
| A — real Docker CLI and allowlist | PASS |
| B — socket activation and pressure handling | PASS |
| C — systemd hardening | VERIFIED; one non-applicable NOT VERIFIED item |
| D — backupctl and rclone local alias transfers | PASS |
| E — real MongoDB dump and isolated restore | PASS |
| F — 1,806-request fuzz | PASS |
| Final | **54 PASS, 19 VERIFIED, 1 NOT VERIFIED, 0 FAIL** |

## 6. VPS parity and remaining limitations

The VPS inventory recorded:

- Ubuntu 22.04.5 LTS
- systemd 249.11-0ubuntu3.23
- Docker 29.10.1 client/server
- cgroup v2
- Python 3.10.12
- rclone 1.76.1
- GnuPG 2.2.27
- kernel 5.15.0-204-generic
- Docker storage driver `overlayfs`

The runner reproduced Ubuntu 22.04.5, systemd 249.11, Docker 29.10.1, cgroup v2, Python 3.10.12, rclone 1.76.1 and GnuPG 2.2.27. It did **not** reproduce the VPS kernel (runner kernel was 6.8.0-1077-azure) or the VPS storage driver (`overlayfs` vs runner `overlay2`).

Still NOT VERIFIED:

1. Broker and MongoDB container behavior on the exact VPS kernel 5.15 and `overlayfs` storage driver.
2. Actual VPS installation and systemd socket activation.
3. Real ParsPack and Google Drive provider operations, credentials, rate limits and external uploads.
4. Actual VPS Staging/Production backup and restore.
5. Independent private-key recovery and decryption of a real external archive.
6. External image archive restore and full image integrity.
7. Actual timer/scheduler behavior on the VPS.

## 7. Readiness decision

- **Docker 29.10.1 version compatibility:** PASS on Ubuntu 22.04 / systemd 249 / cgroup v2 in the disposable runner.
- **rclone 1.76.1 version compatibility:** PASS for the tested backupctl flows against synthetic local alias remotes.
- **Full VPS runtime parity:** PARTIAL because kernel and storage driver differ.
- **VPS Staging installation:** NOT APPROVED.
- **Production installation:** NOT APPROVED.
- **Phase 10 overall:** NOT COMPLETE.

No VPS change is authorized by this report. Before Staging installation, resolve whether the kernel/storage-driver difference requires a separate host-parity test, then prepare the host-specific migration plan around the existing legacy service and backup-directory ownership. Any installation, daemon reload, service enable/start/restart, backup, upload, restore, retention or deletion requires separate explicit approval.
