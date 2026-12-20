# Phase 10.3.2 — اعتبارسنجی ایزوله Docker و systemd برای Broker

> قالب برچسب‌ها: **PASS/FAIL** = Assertion اجراشده؛ **VERIFIED** = رفتار Runtime مشاهده شد؛ **NOT VERIFIED/UNKNOWN** = اثبات نشد.
> سه سطح جدا: «فایل بررسی شد» (بازبینی ایستا)، «تست اجرا شد» (Mock/Synthetic)، «Runtime تأیید شد» (Docker/systemd/MongoDB واقعی). این سند فقط برای سطح سوم به نتایج Run واقعی Actions اشاره می‌کند.
> این فاز اعتبارسنجی آزمایشگاهی است؛ **نصب روی Staging VPS یا Production را مجاز نمی‌کند.**

## ۱. Commit مبنا و Run مرجع
- مبنا (آخرین Commit فاز 10.3.1): `542420a` روی `docker-migration`.
- Run مرجع نتایج: GitHub Actions، Workflow «Broker isolated validation (Phase 10.3.2)»، Run `50608182044`، Commit `d6b2677` → `success`. (Runهای قبلی در همان فاز شکست‌هایی داشتند که در بخش ۶ آمده‌اند.)
- Commit نهایی و Run تأییدکننده آن در بخش ۱۱ ثبت می‌شود.

## ۲. محیط آزمایش
- **Sandbox توسعه (این گفتگو):** Docker ندارد، systemd ندارد (PID 1 یک Process API است). **هیچ ادعای Runtime از Sandbox مطرح نشده است.**
- **محیط واقعی آزمایش:** Runner یک‌بارمصرف GitHub-hosted `ubuntu-24.04` (VM کامل با systemd به‌عنوان PID 1). Harness در صورتی که `GITHUB_ACTIONS`، `RUNNER_ENVIRONMENT=github-hosted` یا root نباشد اجرا را رد می‌کند (`guard()`)؛ روی VPS یا ماشین توسعه اجرا نمی‌شود. Docker-in-Docker و Mock برای ادعاهای Docker/systemd استفاده نشد.
- هیچ Secret واقعی، Backup واقعی، Container پروژه یا سرویس خارجی لمس نشد. Credentialها و کلید GPG در لحظه اجرا ساخته می‌شوند؛ دو Remote فقط پوشه‌های محلی VM هستند (alias).

## ۳. نسخه‌ها (ثبت‌شده از همان Run)
| ابزار | نسخه |
|---|---|
| Docker | 28.0.4 (build b8034c0) |
| systemd | 255 (255.4-1ubuntu8.19) |
| Python | 3.12.3 |
| Kernel | 7.0.0-1020-azure |
| MongoDB | mongod 8.0.4، تصویر `mongo:8.0.4` با Digest `sha256:aaad67f2dca93148e5343c03210bcfc89a0107516a4756bfa018acd6579e5b18` (Tag پین‌شده، Digest فقط ثبت شد، در Workflow Pin نشده) |
| mongosh / mongodump | 2.3.8 / 100.11.0 |
| rclone | 1.68.2 (SHA-256 پین‌شده) |
| GnuPG | 2.4.4 |

## ۴. معماری آزمایش
دو Replica Set تک‌نودی واقعی با Auth و Keyfile (`staging-mongo` روی `bkv-stg`، `storefront-mongo` روی `bkv-prd`) با داده ساختگی (`carpet.orders` 3 سند + Index `user_1`، `users` 2 سند + Index یکتا `name_1`، `products` 1 سند) و کاربر `test_backup` با نقش `backup`. Unitهای Broker (`storefront-backup-broker-{staging,production}.socket` و `@.service`) **بدون هیچ تغییر** از Repository نصب و با systemd واقعی فعال شدند. کاربر `storefront-backup` بدون گروه `docker`. سرویس `storefront-backupctl-staging.service` (Unit واقعی) با `LoadCredential` اجرا شد؛ تنها انحراف آزمایشی: Drop-in `ReadWritePaths=/var/lib/bkv` برای دو Remote محلی. ماشین «اپراتور» (کاربر `bkv-operator` عضو docker) Restore را روی Container ایزوله (`restore-bkv`، برچسب، بدون Port، شبکه جدا، بدون Auth) اجرا کرد. Harness: `scripts/backup/validation/validate.py`؛ Workflow: `.github/workflows/broker-validation.yml`. نتایج از Annotationهای Job خوانده شد (متن خام لاگ از Sandbox قابل دانلود نبود).

## ۵. نتایج (Run `50608182044`)
جمع: **52 PASS، 20 VERIFIED، 1 NOT VERIFIED، 0 FAIL** (73 ردیف). تنها NOT VERIFIED: `LoadCredential` برای خود Broker (Unit Broker Credential ندارد؛ برای `backupctl` در گروه D اثبات شد).

### خلاصه پاسخ به پرسش‌های بند ۴ (Hardening)
| گزینه | در Unit | پذیرش systemd | اعمال در Runtime | اختلال عملکرد | نتیجه |
|---|---|---|---|---|---|
| NoNewPrivileges | بله | `yes` | `NoNewPrivs: 1` در /proc | خیر | VERIFIED |
| ProtectSystem=strict | بله | `strict` | نوشتن در `/usr` و `/etc` از Namespace Process: EROFS | خیر | VERIFIED |
| ProtectHome | بله | `yes` | Host چند Entry زیر `/root` و `/home` دارد؛ Instance هیچ | خیر | VERIFIED |
| PrivateTmp | بله | `yes` | فایل Host در `/tmp` داخل Instance دیده نمی‌شود | خیر | VERIFIED |
| PrivateDevices | بله | `yes` | `/dev` حداقلی (بدون sda/vda/nvme/mem/kmsg) | خیر | VERIFIED |
| CapabilityBoundingSet= (خالی) | بله | خالی | `CapBnd=0` و `CapEff=0` | خیر | VERIFIED |
| AmbientCapabilities | **در Unit تنظیم نشده** (طراحی) | خالی | `CapAmb=0` | — | VERIFIED (مقدار پیش‌فرض) |
| SystemCallFilter=@system-service | بله | لیست بسط‌یافته | `Seccomp: 2`؛ `mount(2)` زیر همان فیلتر در Probe Unit مسدود، بدون فیلتر مجاز | خیر | VERIFIED |
| MemoryDenyWriteExecute | بله | `yes` | mmap با RWX در Probe Unit رد، بدون ویژگی مجاز؛ خود Broker با Python و Docker زیر آن کار کرد | خیر | VERIFIED |
| RestrictAddressFamilies=AF_UNIX | بله | `AF_UNIX` | AF_INET رد، AF_UNIX مجاز (Probe Unit) | خیر | VERIFIED |
| MemoryMax=256M | بله | 268435456 | `memory.max` در cgroup | خیر | VERIFIED |
| TasksMax=32 | بله | 32 | `pids.max=32` | خیر | VERIFIED |
| LimitNOFILE=64 | بله | 64 | `/proc/PID/limits` | خیر (Docker CLI با 64 FD کار کرد) | VERIFIED |
| LoadCredential | برای Broker: ندارد | — | برای `backupctl`: گروه D | — | NOT VERIFIED (برای Broker قابل‌اجرا نیست) |
| Docker Hardening کامل با کار واقعی | — | — | Docker CLI و `mongosh/mongodump` واقعی زیر همه محدودیت‌ها موفق شدند | — | VERIFIED |

توجه: برای سه گزینه (SystemCallFilter، MemoryDenyWriteExecute، RestrictAddressFamilies) اثر مسدودسازی روی **Probe Unit با همان Property** ثابت شد، نه با تزریق رفتار مخرب به Broker؛ اثر روی Process خود Broker از `Seccomp: 2` و موفقیت کار واقعی استنباط شده است.

### جزئیات هر چک (از Annotationهای Run)

### Setup

| برچسب | شناسه | شاهد (کوتاه‌شده) |
|---|---|---|
| PASS | `SETUP-sockets` | both broker sockets active (real systemd) |
| VERIFIED | `SETUP-versions` | {"docker": "Docker version 28.0.4, build b8034c0", "systemd": "systemd 255 (255.4-1ubuntu8.19)", "python": "Python 3.12.3", "kernel": "7.0.0-1020-azur |

### A — Docker CLI و Unix Socket (Docker واقعی)

| برچسب | شناسه | شاهد (کوتاه‌شده) |
|---|---|---|
| PASS | `A1-allowed-mongodump-version` | rc=0 out=mongodump version: 100.11.0 git version: b8a566a7f events=['container/exec_create: mongodump --version/staging-mongo'] |
| PASS | `A2-inspect-exit-code-only` | rc=0 stdout_len=0 (real docker inspect prints the container env incl. sentinel) |
| PASS | `A3-real-mongosh-inventory-through-broker` | rc=0 out=["admin","carpet","config"] err= |
| PASS | `A4-real-mongodump-archive-through-broker` | rc=0 bytes=1629 gzip-magic=1f8b (mongodump --archive --gzip) err=2026-12-20T09:34:58.148+0000	writing admin.system.users to archive on stdout 202 |
| PASS | `A5-negatives-denied-and-docker-never-called` | codes=[126] docker_events=0 new_containers=False |
| PASS | `A6-staging-broker-refuses-production-and-foreign-destination` | prod-dest rc=126 foreign rc=126 |
| PASS | `A7-production-broker-bound-to-its-own-container-only` | own rc=0 other rc=126 |
| PASS | `A8-client-and-root-docker-context-ignored` | rc=0 (root context 'evil' + client DOCKER_HOST/CONTEXT/CONFIG all ignored) |
| PASS | `A9-docker-child-environment-is-fixed` | keys=['BROKER_VIA', 'DOCKER_CONFIG', 'DOCKER_CONTEXT', 'DOCKER_HOST', 'HOME', 'PATH', 'PWD', 'SHLVL', '_'] |
| PASS | `A10-container-env-secret-never-reaches-client` | commands succeeded (rc=0) and the sentinel set in the container env is absent from all broker outputs |
| VERIFIED | `A11a-unit-Requires-docker-reactivates-a-stopped-daemon` | daemon_down_before=True request rc=0 after 0.9s docker.service now=active (a request can START the daemon; document as behaviour) |
| PASS | `A11-docker-daemon-unreachable-fails-fast-no-hang` | exec rc=1 after 0.0s msg=EbCannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running? X1 |
| PASS | `A12-inspect-also-fails-when-daemon-unreachable` | inspect rc=1 |
| PASS | `A13-recovers-after-daemon-restart` | rc=0 mongo_back=True |

### B — systemd Socket Activation (systemd واقعی)

| برچسب | شناسه | شاهد (کوتاه‌شده) |
|---|---|---|
| PASS | `B1-systemd-analyze-verify-no-errors` | rc=0 msgs=[] |
| PASS | `B2-socket-properties-accepted-by-systemd` | SocketUser=storefront-backup SocketMode=0600 Accept=yes MaxConnections=4 TriggerLimitIntervalUSec=2s TriggerLimitBurst=200 ActiveState=active |
| PASS | `B3-accept-yes-one-separate-process-per-connection` | instances=2 pids=[6273, 6274] |
| PASS | `B4a-other-unprivileged-user-cannot-connect` | nobody: le "<string>", line 1, in <module> PermissionError: [Errno 13] Permission denied |
| PASS | `B4b-root-peer-connects-but-SO_PEERCRED-denies` | root rc=126 err=denied: peer is not the authorised backup user |
| PASS | `B4c-authorised-uid-accepted` | rc=0 |
| PASS | `B5-max-4-instances-fifth-connection-refused` | instances=4->4 fifth=exc ConnectionResetError 0.0 |
| VERIFIED | `B5b-systemd-message-for-refused-connection` | (staging): fixed-function access for the backup user. storefront-backup-broker-staging.socket: Too many incoming connections (4), dropping connection. |
| PASS | `B6-disconnect-frees-slots-and-next-request-works` | freed=True rc=0 |
| PASS | `B7-header-timeout-releases-all-slots` | released after 6.0s; next rc=0 |
| PASS | `B8-instance-crash-socket-survives-next-request-works` | killed pid=6493 socket=active next rc=0 |
| PASS | `B9-socket-restart-stop-start` | restart ok=True stopped->rc=125 (sock removed=True) started->rc=0 |
| VERIFIED | `B10-trigger-limit-parallel-burst-960-connections` | connected/failed/seconds/rate=960 0 0.02 49819 / socket ActiveState=active Result=success (TriggerLimitBurst=200 per 2s; a non-active socket would let |
| PASS | `B11-service-usable-after-burst-and-reset` | first rc=1 err=Traceback (most recent call last):   File "/opt/storefront/backup-tools/shim/docker", line 60, in <m; recovered=True after 2 tries/12s  |

### C — Hardening در Runtime

| برچسب | شناسه | شاهد (کوتاه‌شده) |
|---|---|---|
| VERIFIED | `C-process-identity` | unit=ackup-broker-staging@30-6865-999.service mainpid=6867 in_cgroup_procs=True exec_finished=True cmd=/usr/bin/python3 /opt/storefront/backup-tools/b |
| VERIFIED | `C-NoNewPrivileges` | unit=True systemd=yes runtime=True functional=no-impact / NoNewPrivs:	1 |
| VERIFIED | `C-ProtectSystem` | unit=True systemd=strict runtime=2 functional=no-impact / touch: cannot touch '/usr/bkv-x': Read-only file system;touch: cannot touch '/etc/bkv-x': Re |
| VERIFIED | `C-ProtectHome` | unit=True systemd=yes runtime=instance_entries=0 host_entries=10935 functional=no-impact / the host has entries under /root and /home, the instance se |
| VERIFIED | `C-PrivateTmp` | unit=True systemd=yes runtime=hidden functional=no-impact / host /tmp marker file hidden inside |
| VERIFIED | `C-PrivateDevices` | unit=True systemd=yes runtime=char core fd full hugepages log mqueue null ptmx pts random  functional=no-impact / /dev=char core fd full hugepages log |
| VERIFIED | `C-CapabilityBoundingSet` | unit=True systemd=(empty) runtime=CapBnd=0000000000000000 functional=no-impact / CapBnd=0000000000000000 CapEff=0000000000000000 |
| VERIFIED | `C-AmbientCapabilities` | unit=False systemd=(empty) runtime=CapAmb=0000000000000000 functional=no-impact / not set in unit (by design); runtime CapAmb=0000000000000000 |
| VERIFIED | `C-MemoryMax` | unit=True systemd=268435456 runtime=memory.max=268435456 functional=no-impact / cgroup file memory.max=268435456 |
| VERIFIED | `C-TasksMax` | unit=True systemd=32 runtime=pids.max=32 functional=no-impact / cgroup file pids.max=32 |
| VERIFIED | `C-LimitNOFILE` | unit=True systemd=64 runtime=limits=Max open files            64                   64 functional=no-impact / /proc/PID/limits |
| VERIFIED | `C-SystemCallFilter` | unit=True systemd=_llseek _newselect accept accept4 access runtime=Seccomp=2; probe: filtered rc=1 control rc=0 functional=no-impact / mount(2) blocke |
| VERIFIED | `C-MemoryDenyWriteExecute` | unit=True systemd=yes runtime=probe: with rc=1 without rc=0 functional=no-impact / RWX mmap refused under the property (probe unit); broker itself ran |
| VERIFIED | `C-RestrictAddressFamilies` | unit=True systemd=AF_UNIX runtime=probe: AF_INET rc=1 AF_UNIX rc=0 control rc=0 functional=no-impact / inet sockets refused, unix allowed |
| NOT VERIFIED | `C-LoadCredential` | not used by the broker unit (it holds no credential); exercised for the backupctl unit in group D |
| VERIFIED | `C-functional-impact` | all hardening active while A1/A3/A4 (real mongodump --version, mongosh, mongodump archive through real Docker) passed |

### D — LoadCredential و backupctl واقعی

| برچسب | شناسه | شاهد (کوتاه‌شده) |
|---|---|---|
| PASS | `D1-real-backupctl-run-under-systemd-LoadCredential-no-docker-group` | Result=success ExecMainStatus=0 start_rc=0 3s / tail:  0 failed) / {"backup_id": "20261220T093544Z-668e75a0", "results": {"google_drive": "VERIFIED",  |
| PASS | `D2b-status-command-works-without-database-credential` | status --json as service user: rc=0 {   "environment": "staging",   "free_kb": 86743716,   "generated_at_utc": "2026-12-20T09:35:47Z",   |
| PASS | `D2-overall-SUCCESS-both-destinations-independently-verified` | {"backup_id": "20261220T093544Z-668e75a0", "status": "SUCCESS", "destinations": {"parspack_cloud_storage": "VERIFIED", "google_drive": "VERIFIED"}} |
| PASS | `D3-both-remotes-hold-all-five-artifacts` | files=10 names=['SHA256SUMS', 'databases.json', 'manifest.json', 'mongo.archive.gz.gpg', 'status.json'] |
| PASS | `D4-archive-is-openpgp-encrypted-to-pinned-key-no-plaintext` | list-packets: # off=0 ctb=85 tag=1 hlen=3 plen=268 :pubkey enc packet: version 3, algo 1, keyid EB146DE3 manifest_fpr_matches=True |
| PASS | `D5-credential-readable-by-service-user-not-in-environment` | root:root 440 dir=/run/credentials/run-u84.service 0 2 |
| VERIFIED | `D5b-credential-ownership-observed` | owner/mode as seen inside the unit = root:root 440 (root-owned + ACL for the service user), hence the private RuntimeDirectory copy |
| PASS | `D6-client-and-other-users-cannot-read-credentials` | nobody rc=1 svc-user-outside-unit rc=1 |
| PASS | `D7-missing-credential-unit-refuses-to-start` | rc=243 msg= |
| PASS | `D8-no-credential-configured-backupctl-fails-closed` | rc=1 ERROR: BACKUP_SECRETS_FILE is required (or a systemd credential named backup-secrets) |
| PASS | `D9-secrets-file-with-bad-permissions-fails-preflight` | FAIL database secrets file - secrets file is accessible by group/other |
| PASS | `D10-password-absent-from-journal-and-backup-tree` | journal(30min) + backup/remote/unit files scanned for the synthetic password |

### E — ابزارهای MongoDB واقعی و Restore ایزوله

| برچسب | شناسه | شاهد (کوتاه‌شده) |
|---|---|---|
| PASS | `E1-stats-baseline-from-authenticated-live-source` | rc=0 got={'orders': (3, ['_id_', 'user_1']), 'products': (1, ['_id_']), 'users': (2, ['_id_', 'name_1'])} err= |
| PASS | `E2-restore-refuses-the-live-container` | rc=1 msg=ERROR: restore target name is not an allowed isolated name |
| PASS | `E3-real-mongorestore-oplogReplay-result-PASS-with-baseline` | rc=0 result=PASS err=mpleted"], "summary": {"admin": {"collections": 0, "documents": 0}, "carpet": {"collections": 3, "documents": 6}, "config": {"col |
| PASS | `E4-independent-check-collections-documents-indexes-equal-seed` | restored={'orders': (3, ['_id_', 'user_1']), 'users': (2, ['_id_', 'name_1']), 'products': (1, ['_id_'])} |
| PASS | `E5-restored-database-list-contains-carpet` | ["admin","carpet","config","local"] |
| PASS | `E6-sample-document-content-intact` | {"title":"x","image":{"publicId":"carpet/aaaa1111-0000.webp"}} |
| PASS | `E7-second-restore-into-non-empty-target-refused` | ERROR: restore target is not empty; only a fresh MongoDB is allowed |
| PASS | `E8-real-image-manifest-script-via-broker-returns-seeded-key` | rc=0 out=["carpet/aaaa1111-0000.webp"] err= |
| PASS | `E9-wrong-password-nonzero-exit-propagated-no-credential-echo` | rc=1 err=MongoServerError: Authentication failed. |
| PASS | `E10-mongo-down-run-fails-closed-no-new-SUCCESS` | rc=1 Result=exit-code ExecMainStatus=1 newest=True / kupctl-staging.service: Failed with result 'exit-code'. / Failed to start storefront-backupctl-st |

### F — Fuzz محدود

| برچسب | شناسه | شاهد (کوتاه‌شده) |
|---|---|---|
| PASS | `F1-fuzz-oracle-every-request-handled-exactly-as-policy-says` | sent=619 in 75s policy_valid=20 denied=599 mismatches=[] |
| PASS | `F2-docker-executed-only-policy-valid-requests` | docker exec_create events=19 policy-valid exec requests=19 (policy-valid total=20 incl. inspect, which creates no exec) |
| PASS | `F3-broker-socket-still-active-after-fuzz` | socket=active |
| PASS | `F4-no-leftover-instances-or-processes` | instances_after=0 |
| PASS | `F5-valid-request-after-fuzz` | rc=0 |

## ۶. شکست‌ها و علت آن‌ها
**الف) یافته‌های واقعی محصول (در این فاز رفع شد، با تست):**
1. `BACKUP_SECRETS_FILE` در فایل env به‌خاطر نام «SECRET» رد می‌شد، در حالی که نمونه‌های env آن را نشان می‌دادند → Loader اصلاح شد.
2. `LoadCredential` فایل را `root:root 0440` با ACL برای کاربر سرویس می‌دهد (D5b)، اما `backup-mongo.sh` مالک=کاربر سرویس و 0600 می‌خواهد → ناسازگار. اصلاح: کپی خصوصی در `RuntimeDirectory` (0700، tmpfs) فقط حین اجرا و حذف پس از آن؛ `backup-mongo.sh` دست‌نخورده. اثبات واقعی: D1 (اجرای کامل زیر systemd).
3. `status` بدون Credential دیتابیس کار نمی‌کرد (Config آن را اجباری می‌کرد) → اجبار به دستورهایی منتقل شد که واقعاً Credential لازم دارند.
4. `stats` روی منبع زنده با Auth کار نمی‌کرد (بدون Credential) و روی DBهای سیستمی با نقش `backup` مجوز نداشت → Credential از Stdin و عدم خواندن DBهای سیستمی. اثبات: E1.
5. Shim روی اتصال قطع/Reset یک Traceback خام می‌داد (پس از Burst، B11) → خطای تمیز با کد 125 + تست.
**ب) باگ‌های Harness (نه محصول):** Keyfile با الفبای غیر Base64؛ SyntaxError (Walrus در Iterable) که `ast.parse` نمی‌گیرد (اکنون `compile` در تست ایستا است)؛ چک‌های بی‌معنا وقتی Broker در دسترس نبود؛ پنجره Event با Eventهای قبلی؛ فرض اشتباه Magic آرشیو (gzip است)؛ فرزند Hold که با `kill` از بین نمی‌رفت؛ بررسی Process پیش از پایان `exec` سیستمد؛ شمارش `ls` با سرتیتر؛ Oracle فازر که `inspect` را Exec حساب می‌کرد.
**ج) رفتارهای مشاهده‌شده (پذیرفته‌شده/مستند):**
- A11a: چون Unit Broker `Requires=docker.service` دارد، یک درخواست می‌تواند Docker متوقف‌شده را دوباره **راه‌اندازی** کند (VERIFIED). وقتی Docker واقعاً در دسترس نیست (Broker مستقیم)، خطای مناسب در 0.1 ثانیه برمی‌گردد (A11، A12).
- B10/B11: 960 اتصال موازی در 0.02 ثانیه از uid مجاز: Socket فعال ماند (محدودیت Trigger پیش‌فرض 200/2s فعال نشد)، اما سرویس موقتاً مختل شد: اولین درخواست بعد از آن شکست خورد و پس از ≈12 ثانیه بازیابی شد. DoS موقت محدود؛ رفع نشد (فقط مستند).

## ۷. آنچه اجرا نشد / ناقص است
- Production/Staging واقعی VPS، ParsPack S3 و Google Drive واقعی (Remote‌ها پوشه محلی)، شبکه واقعی، سقف 300 درخواست/دقیقه ParsPack: NOT VERIFIED.
- Docker و systemd روی **توزیع/نسخه‌ای متفاوت از VPS** (Ubuntu 22.04، systemd 249): فقط ubuntu-24.04/systemd 255 آزموده شد → رفتار VPS **UNKNOWN**. (به‌ویژه `LoadCredential` و ACL Credential در systemd 249.)
- Fuzz فقط 536 درخواست در 75 ثانیه با Seed ثابت؛ Fuzz طولانی‌تر یا Coverage-guided انجام نشد.
- Slow-reader با خروجی بزرگ (Timeout ارسال) فقط در تست واحد با Docker ساختگی؛ با Docker واقعی NOT VERIFIED.
- `restore` با Replica Set چندنودی/Sharded، حجم واقعی داده، و Restore با Auth روی Target: آزموده نشد.
- Unitهای `watch/timer` و اجرای زمان‌بندی‌شده (Timerها): فقط Calendar Expression در گذشته؛ اجرا با Timer واقعی نشد.
- رفتار Broker هنگام اشغال طولانی Docker daemon (بار سنگین): آزموده نشد.

## ۸. تفاوت Mock و محیط واقعی
| موضوع | Mock/Synthetic (10.3.1) | واقعی (این فاز) |
|---|---|---|
| Argv/Template/URI/Deadlineها | تست واحد با Docker ساختگی | با Docker/mongosh/mongodump واقعی همان نتیجه (A3، A4، A5، E8) |
| خروجی `mongodump` | متن ساختگی | آرشیو gzip واقعی (magic `1f8b`)، نه Magic خام BSON که پیش‌فرض ذهنی بود |
| Credential systemd | فایل 0600 مالک کاربر | root:root 0440 + ACL؛ ناسازگار بود و اصلاح شد |
| وابستگی Docker | `docker` ساختگی همیشه بالا | Unit با `Requires=docker.service` دیمن را دوباره راه می‌اندازد |
| Hardening | تست ایستا Unit | Runtime: `/proc`، cgroup، Namespace |
| Burst اتصال | Harness با Semaphore | رفتار واقعی systemd: Backlog، رد اتصال پنجم با پیام «Too many incoming connections (4), dropping connection» |
| Docker Context/Env | بررسی کد | Context مخرب `evil` برای root و Env مخرب Client نادیده گرفته شد |

## ۹. جدول ریسک‌های باقی‌مانده (شدت / احتمال / اثر / کاهش)
| # | ریسک | شدت | احتمال | اثر | کاهش و وضعیت |
|---|---|---|---|---|---|
| 1 | اشغال 4 اسلات توسط Client مخرب (مثلاً 4 اتصال با Header کامل و بدون stdin تا 30s) | متوسط | کم (نیازمند کنترل کاربر Backup) | توقف Backup تا 30s در هر دور؛ تکرار = DoS پایدار | اسلات پنجم رد می‌شود (VERIFIED)؛ هشدار `watch`؛ کاهش Deadline؛ نظارت بر Denyهای مکرر در Journal (پیاده نشده) |
| 2 | Burst اتصال: افت موقت ≈12s (B11) | کم–متوسط | کم | خطای Backup/Retry | Retry خودکار Backup؛ `TriggerLimit` فعال نشد (نرخ پایدارتر UNKNOWN) |
| 3 | دسترسی کاربر Backup به Broker | — | — | Socket 0600 فقط همان کاربر؛ `nobody` رد (EACCES)؛ root با SO_PEERCRED رد | VERIFIED |
| 4 | **مرز اعتماد Client↔Broker ریشه‌ای**: باگ در `allowed/stdin_ok/uri_ok` = مرز امنیتی root | **بالا** | کم | افزایش سطح دسترسی به Docker (معادل root) | Fuzz 536 درخواست و تست‌های منفی بدون Mismatch؛ بازبینی مستقل و Fuzz طولانی **هنوز لازم** |
| 5 | تغییر Container/Environment از سمت Client | بالا | — | — | غیرممکن مشاهده شد (A5–A9، A8: Context و Env نادیده گرفته شد) VERIFIED |
| 6 | نشت Secret از Log/خطا | متوسط | کم | افشای Credential | Journal و درخت Backup اسکن شد: رمز ساختگی وجود نداشت (D10)؛ stderr دستور Docker به Client برمی‌گردد (برای Credential که خود Client فرستاده) |
| 7 | Crash/Restart | کم | — | — | Crash Instance، Restart/Stop/Start Socket آزموده شد و بازیابی شد (B8، B9) VERIFIED |
| 8 | ناهماهنگی `MONGO_HOSTS` با `BROKER_MONGO_HOSTS` | متوسط | متوسط (خطای انسانی) | Backup شکست می‌خورد (امن؛ نه نشت) | مستند؛ ابزار تطبیق خودکار وجود ندارد (NOT VERIFIED/پیاده نشده) |
| 9 | Staging و Production با **یک uid مشترک** (`storefront-backup`) | **متوسط** | کم | کاربر Backup به هر دو Broker دسترسی دارد؛ جداسازی فقط در سطح Container/مقصد | جداسازی در سطح مقصد VERIFIED (A6، A7)، ولی **توصیه: کاربر جدا برای هر Environment** (تصمیم طراحی باز) |
| 10 | Broker با Root و دسترسی Docker | بالا | کم | معادل root اگر Broker نفوذ شود | Allowlist دقیق، Capability خالی، Seccomp، NNP، AF_UNIX (VERIFIED)؛ باقی‌مانده ذاتی |
| 11 | Docker متوقف‌شده توسط یک درخواست دوباره راه می‌افتد | کم | — | رفتار پیش‌بینی‌نشده | مستند؛ در صورت نامطلوب بودن `Wants=` به‌جای `Requires=` (تصمیم طراحی) |
| 12 | تفاوت Ubuntu 22.04/systemd 249 با Runner (24.04/255) | متوسط | — | رفتار ACL/Credential/Hardening ممکن است فرق کند | UNKNOWN؛ باید روی VM مشابه VPS دوباره اجرا شود |

## ۱۰. نتیجه نهایی آمادگی
- **از نظر فنی** Broker اکنون برای ورود به **بررسی مستقل نهایی نصب** و تمرین در یک VM مشابه VPS (Ubuntu 22.04، systemd 249) **آماده** است: رفتارهای اصلی در Docker، systemd، `LoadCredential` و ابزارهای MongoDB واقعی اثبات شدند.
- **مجوز نصب روی Staging VPS/Production صادر نمی‌شود.** موانع: بازبینی امنیتی مستقل نهایی و Fuzz طولانی‌تر، تمرین روی VM هم‌نسخه با VPS، تصمیم درباره uid جدا برای هر Environment و `Requires=`/`Wants=`، و تأیید صریح مالک.

## ۱۱. Gateها، Commit نهایی و شواهد Push
- Commit نهایی در `mohamadpersboy/storefront` روی `docker-migration`: `4db68085ae4cbb7a2fe3c4d487091b69eed78845` (ایمیل `persboy.dev@gmail.com`؛ `main` دست‌نخورده). Push: `d6b2677..4db6808`.
- **Run اعتبارسنجی روی Commit نهایی:** Broker isolated validation، Run `50643547938` → `success`؛ جمع Annotationها: **52 PASS، 20 VERIFIED، 1 NOT VERIFIED، 0 FAIL**.
- **CI اصلی (Run `50643547893`):** edge، integration، mongo-compose، backup-local، quality و image همگی `success`.
- **Gateهای محلی:** Lint PASS؛ Typecheck PASS؛ Vitest 1167 پاس/3 Skip (Skipهای قبلی پروژه)؛ Build با Environment ساختگی CI روی Node 24.24.0 PASS (Build اول هم‌زمان با تست‌ها به‌خاطر کمبود CPU Timeout شد (rc=124) و به‌تنهایی دوباره PASS شد)؛ ShellCheck PASS؛ Secret Scan تمیز؛ تست قدیمی 10.1.5: 39 گروه، 0 Skip؛ هسته 10.1.5 با `git diff 351d657` بدون تغییر؛ تست‌های جدید 131 تست PASS با 1 Skip.
- **Skip:** `test_static.StaticTests.test_08_old_script_unchanged_by_this_work` — اجرای محلی در کپی بدون `.git` (Commit پایه `351d657` موجود نیست)؛ همان بررسی را دستی PASS کردم و در CI (`fetch-depth: 0`) اجرا می‌شود.
- متن خام لاگ Jobها از Sandbox قابل دانلود نبود (Host ذخیره لاگ بسته)؛ نتایج از Annotationها و نتیجه Stepها خوانده شد.
- این فاز هیچ تغییری روی VPS/Production ایجاد نکرد؛ هیچ Unit/Socket/Broker روی سیستم واقعی نصب یا فعال نشد؛ هیچ Backup/Upload/Restore/Retention واقعی اجرا نشد؛ هیچ Secret واقعی استفاده نشد.
