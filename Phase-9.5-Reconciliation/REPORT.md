# Phase 9.5 — Documentation & Infrastructure Reconciliation (گزارش)

تاریخ: 2026-12-14 — Branch: `docker-migration` — Commit: `c424c1a18ea895ed11e2577e2b014f6d40fac859` (پدر: `62b1991`)
نکته: پوشه `Phase-9.5/` از قبل گزارش دیگری دارد (F1/F3 Discovery). برای جلوگیری از بازنویسی، این گزارش در `Phase-9.5-Reconciliation/` است.

## A. وضعیت کلی
- مستندات فاز ۹: ~۷۰٪ (کد VERIFIED؛ وضعیت واقعی VPS NOT VERIFIED).
- مستندات فاز ۱۰: ~۶۰٪ (کد و طراحی مستند شد؛ هیچ اجرای VPS، Upload، Restore نیست).
- تطبیق GitHub ↔ VPS: **NOT VERIFIED** (دسترسی به VPS نبود).

## B. تعارض‌ها
| تعارض | اقدام | وضعیت |
|---|---|---|
| age/gpg در Master Prompt | اصلاح به GPG | FIXED IN DOCUMENTATION |
| `CLAUDE.md` بدون بخش فاز ۱۰ | بخش Phase 9.5 افزوده شد | FIXED IN DOCUMENTATION |
| `LOCAL_COMPLETE` «ثبت می‌شود» | در کد فقط stdout؛ `status.json`=PENDING | FIXED IN DOCUMENTATION |
| `/media` در Nginx (Master Prompt) | در Nginx عمداً نیست | FIXED IN DOCUMENTATION |
| `--trust-model always` در Backup | Recipient باید Fingerprint کامل باشد | ACCEPTED RISK + TODO |
| Runbook Mongo در برابر Compose | مقایسه نشد | NOT VERIFIED |
| Risk Register / COLLABORATION-RULES / طرح GPG | در هیچ Repo نیست | NEEDS USER APPROVAL (فایل لازم) |
| Commit/کلید/کانتینرهای VPS | اسکریپت فقط‌خواندنی ساخته شد | NEEDS VPS CHANGE (اجرای مالک) |

## C. فایل‌ها (Repo `storefront`)
جدید: `docs/VPS-GITHUB-RECONCILIATION.md`، `INFRASTRUCTURE-OPEN-ITEMS.md`، `PHASE9-INFRASTRUCTURE-STATUS.md`، `PHASE10-BACKUP-ARCHITECTURE.md`، `PHASE10-ENCRYPTION-GPG.md`، `PHASE10-RESTORE-RUNBOOK.md`، `PHASE10-IMAGES-BACKUP.md`، `PHASE10-RETENTION-AND-ALERTING.md`، `scripts/vps/reconcile-readonly.sh`.
اصلاح: `CLAUDE.md`، `README.md`، `docs/MASTER-PROMPT-VPS-MIGRATION.md`.
عمداً ساخته نشد: `PHASE9-NGINX/SSL/MONITORING-RUNBOOK.md` (محتوا در `PHASE9-EDGE-RUNBOOK.md` است؛ تکرار نشد).

## D. تست‌ها (Node 22 محلی؛ پروژه Node 24 می‌خواهد)
Lint ✅ — Typecheck ✅ — Test ✅ (1167 pass، 3 skip) — Build ✅ (با Env ساختگی CI؛ بدون Env شکست می‌خورد) — Backup synthetic ✅ (13 assertions) — Secret scan الگویی ✅ (gitleaks محلی نصب نیست؛ CI اجرا می‌کند) — `git diff --check` ✅ — لینک‌های Markdown ✅ — shellcheck NOT VERIFIED (نصب نیست) — CI روی Commit جدید NOT VERIFIED.

## E. Production
هیچ تغییری روی VPS یا Production انجام نشد. هیچ دستوری روی VPS اجرا نشد.

## F. باقی‌مانده
اجرای `sudo bash /opt/storefront/repo/scripts/vps/reconcile-readonly.sh` و ارائه خروجی؛ ارائه سه سند گمشده؛ Restore آزمایشی؛ Timer/Upload/Retention/Backup تصاویر و تنظیمات.

## G. ریسک‌ها
R-01 NOT VERIFIED (حل‌شده نیست)؛ R-03/04/06/07/08/09/10 OPEN؛ R-11/12 MITIGATED جزئی. جزئیات: `docs/INFRASTRUCTURE-OPEN-ITEMS.md`. Register اصلی دیده نشد.

## H. Commit
`c424c1a18ea895ed11e2577e2b014f6d40fac859` روی `docker-migration`؛ Push تأیید شد (ls-remote).

## I. ادامه
Phase 9.5 → مرحله **B1/B2**: خروجی reconcile + سه سند → تکمیل جدول VPS و Risk Register → سپس Phase 10 بخش Upload.
