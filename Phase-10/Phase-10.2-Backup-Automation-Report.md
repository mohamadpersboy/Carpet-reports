# Phase 10.2 / 10.3 — گزارش خودکارسازی Backup و Broker دسترسی Docker

- Commit: `385132c` روی `docker-migration` (storefront)؛ main دست‌نخورده.
- VPS / Production: **هیچ تغییری** (بدون Backup، Upload، Restore، Retention، نصب یا فعال‌سازی Systemd).

## Gateها (Workspace نهایی)
| Gate | نتیجه |
|---|---|
| Lint | PASS |
| Typecheck | PASS |
| Test (vitest) | PASS — 1167 پاس، 3 Skip |
| Build (Node 24.24.0، Environment ساختگی CI) | PASS |
| Secret scan | PASS (فقط الگوی Regex خود تست) |
| تست 10.1.5 (`test-backup-mongo.sh`) | PASS — 39 گروه، 0 Skip؛ فایل‌های قدیمی بدون تغییر |
| تست‌های جدید (`scripts/backup/test/run-tests.sh`) | PASS — 102 تست، 1 Skip (Git) |

## علت شکست Build محلی (VERIFIED)
Environment ساختگی Job `quality` در `ci.yml` در اجرای محلی نبود. Clone تمیز `docker-migration` بدون Phase 10.2 هم بدون آن Environment همان خطا را می‌دهد (`/api/internal/warmup`)، و با آن Environment روی Node 22 و 24 Build می‌شود.

## تحویل‌ها
- `scripts/backup/backupctl.sh` (preflight, backup, upload, retry, verify, images, config, retention, restore, status, run, watch, stats, setup, schema) + `bk/` + `bkmain.py`.
- قرارداد تنظیمات `config-schema.tsv` (منبع حقیقت)، نمونه‌ها، `docs/PHASE10-BACKUP-ENV-REFERENCE.md` (تولیدشده و تست‌شده).
- Unitها: `storefront-backupctl-*` (8) و `storefront-backup-broker-*` (4)؛ نصب نشده.
- Broker/Shim دسترسی Docker: `docs/PHASE10-DOCKER-ACCESS-BROKER.md`؛ کاربر Backup بدون گروه docker و بدون sudo.
- یافته حین تست: بررسی نبود کلید خصوصی نباید فقط به `gpg --list-secret-keys --no-autostart` تکیه کند؛ بررسی فایل‌های Keyring اضافه شد.

## تصمیم‌های مالک اعمال‌شده
Image Retention فقط Dry-run؛ حذف واقعی در فاز جدا با تأیید مستقل. Docker group برای کاربر Backup رد شد.

## Synthetic در برابر نیازمند سرویس واقعی
| قابلیت | وضعیت |
|---|---|
| منطق Orchestrator، وضعیت‌ها، Retry، Retention، Config، Images، Restore ایزوله، Broker | VERIFIED (Synthetic: Docker/curl ساختگی، GPG موقت، rclone واقعی با Backend محلی) |
| ParsPack S3 و Google Drive واقعی | NOT VERIFIED |
| سقف 300 درخواست/دقیقه در عمل | NOT VERIFIED |
| mongosh/mongodump/mongorestore واقعی | NOT VERIFIED |
| Docker CLI واقعی در Broker، Socket Activation، سخت‌سازی Unit با Python/Docker واقعی | NOT VERIFIED — بازبینی امنیتی مستقل لازم |
| LoadCredential و دسترسی کاربر سرویس به فایل‌های Allowlist | NOT VERIFIED |
| Restore واقعی، کلید خصوصی بازیابی، Backup واقعی Production، Timer، SMS | NOT VERIFIED |
| تشخیص فایل یتیم ParsPack | NOT IMPLEMENTED |
| حذف واقعی تصاویر | NOT IMPLEMENTED (طبق تصمیم مالک) |

## ریسک باقی‌مانده
Broker با Root اجرا می‌شود؛ باگ در `allowed()`/`stdin_ok()` مرز امنیتی است (Fuzz و بازبینی مستقل). Job CI برای تست‌های جدید اضافه نشد (نیاز به Scope Workflow در Token) — TODO.
