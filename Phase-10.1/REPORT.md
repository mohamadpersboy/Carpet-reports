# Phase 10.1 — Harden Local MongoDB Backup Script (گزارش)

تاریخ: 2026-12-14 — Branch: `docker-migration` — Commit: `e91a5bd4c0155bbebb4cf2c8726dbeefd8b34d73` (پدر: `c424c1a`)
**هیچ تغییری روی VPS/Production/Staging انجام نشد. `mongodump` واقعی اجرا نشد. فقط Repository + تست مصنوعی.**

## 1–2. نقص‌ها و علت ریشه‌ای
| # | نقص | علت |
|---|---|---|
| 1 | `status.json` همیشه `PENDING` بود، `LOCAL_COMPLETE` فقط روی stdout | `write_status` وضعیت محلی نداشت؛ فقط یک مقدار ثابت می‌نوشت |
| 2 | Recipient می‌توانست UID یا Key ID مبهم باشد | فقط `gpg --list-keys $RECIPIENT`؛ بدون تطبیق Fingerprint |
| 3 | `--trust-model always` بدون پین هویت | اعتماد کامل به هر کلیدی که UID/ID را بخواند |
| 4 | کلید خصوصی روی میزبان کنترل نمی‌شد | چنین گاردی نبود |
| 5 | کلید منقضی/باطل‌شده شناسایی نمی‌شد | فقط وجود کلید چک می‌شد |
| 6 | فایل Secret با `source` اجرا می‌شد | اجرای کد دلخواه اگر فایل دست‌کاری شود |
| 7 | SIGTERM/SIGINT در میانه Dump کند یا بدون ثبت وضعیت | Pipeline در Foreground؛ Trap تا پایان فرمان به تعویق می‌افتد |
| 8 | Work Dir بعد از SIGKILL/قطع برق می‌ماند | بازیابی نبود |
| 9 | خروجی خطای mongosh/mongodump بدون پاک‌سازی (ریسک درز URI) | stderr مستقیم به ترمینال |
| 10 | پیش‌فرض‌های اتصال/کانتینر بدون اعتبارسنجی؛ ریسک خلط production و staging | نبود Validation |
| 11 | وضعیت `PARTIAL/SUCCESS` قابل‌نوشتن بود | بدون گارد |
| 12 | تست‌ها: فقط ~13 ادعا؛ نبود تست قطع، همزمانی، فضای دیسک، Checksum، Fingerprint | پوشش ناقص |

## 3. فایل‌ها
تغییر: `scripts/backup/backup-mongo.sh` (v10.1.2)، `verify-local-backup.sh`، `test-backup-mongo.sh`، `scripts/vps/reconcile-readonly.sh` (رفع یک یافته ShellCheck)، `docs/PHASE10-BACKUP-LOCAL.md`، `PHASE10-BACKUP-ARCHITECTURE.md`، `PHASE10-ENCRYPTION-GPG.md`، `INFRASTRUCTURE-OPEN-ITEMS.md`، `VPS-GITHUB-RECONCILIATION.md`، `CLAUDE.md`.

## 4. تست‌ها (واقعاً اجرا شد؛ Node 22 محلی)
- `bash scripts/backup/test-backup-mongo.sh`: **PASS (24 گروه)** — ۵ اجرای پیاپی بدون ناپایداری. شامل: ShellCheck، موفقیت، رمزنگاری با کلید موقت، Fingerprint نامعتبر/ناسازگار/پیش‌فرض، کلید ناموجود/منقضی، کلید خصوصی روی میزبان، شکست Dump/Inventory/رمزنگاری/Checksum، فضای کم، همزمانی، SIGTERM، Work Dir مانده، انتقال وضعیت، مقصدهای PENDING، نبود Plaintext، نبود Secret در خروجی، Rerun پس از شکست.
- `shellcheck -S warning` روی همه اسکریپت‌های Backup و `reconcile-readonly.sh`: ✅
- Lint ✅، Typecheck ✅، `npm test` ✅ (1167 موفق، 3 Skip)، Build ✅ (با Env ساختگی CI)
- Gitleaks 8.30.1 (چک‌سام تأییدشده) روی تغییرات Stage‌شده: ✅ بدون نشت. `git diff --check` ✅.
- CI روی Commit جدید: NOT VERIFIED (هنوز دیده نشده).

## 5. بازبینی امنیتی/سازگاری
- Plaintext هرگز روی دیسک نیست (Pipe مستقیم به GPG). Secret در argv/لاگ/Manifest نیست؛ خطاها Mask می‌شوند.
- VPS فقط کلید عمومی لازم دارد؛ وجود کلید خصوصی = توقف.
- `--trust-model always` **عمداً** مانده (پین با Fingerprint کامل). جایگزین نیاز به تغییر ownertrust روی VPS دارد.
- **ریسک سازگاری:** `status.json`/`manifest.json` اکنون Schema 2 است؛ `verify-local-backup.sh` فقط Schema 2 را می‌پذیرد (Backup واقعی قبلی وجود ندارد). `GPG_RECIPIENT` باید حتماً Fingerprint کامل باشد؛ فراخوانی‌های قدیمی با UID رد می‌شوند. `PATH=` در خروجی به `BACKUP_DIR=` تغییر کرد. Staging باید نام کانتینری با `staging` داشته باشد (`staging-mongo` ✓)، Production نباید (`storefront-mongo` ✓).
- **NOT VERIFIED (نیاز به VPS):** رفتار با Docker/Mongo/GPG واقعی روی Ubuntu 22.04 (نسخه gpg)، سرعت و حجم واقعی Dump، رفتار `docker exec` هنگام قطع.

## 6. باقی‌مانده Phase 10
`backup-config.sh`، `backup-images.mjs`، `upload-backups.sh`، `retry-queue.sh`، `verify-backup.sh`، `restore.sh`، `retention.sh`، Timer و هشدار، Upload واقعی، Restore آزمایشی ایزوله. هیچ‌کدام کامل فرض نشده‌اند.

## 7. تأیید صریح
هیچ تغییری روی VPS، Production یا Staging انجام نشد. هیچ اتصال به MongoDB واقعی، هیچ Backup/Restore واقعی، هیچ Upload، Cron/Timer، نصب Package یا اجرای اسکریپت Deploy/Update وجود نداشت.
