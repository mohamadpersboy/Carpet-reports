# Phase 10.1.3 — Security Hardening & SIGKILL Recovery Verification (گزارش)

تاریخ: 2026-12-14 — Branch: `docker-migration` — Commit: `2c5d834352cead9ae6849514b9ed983c4cfb00c7` (پدر: `e91a5bd`)
**هیچ تغییری روی VPS/Production/Staging انجام نشد. `mongodump` واقعی، Backup/Restore واقعی، Upload، Cron/Timer، کلید خصوصی واقعی، ownertrust: هیچ‌کدام.**

## 1. Commit و Push
- `2c5d834352cead9ae6849514b9ed983c4cfb00c7` روی `docker-migration`؛ `ls-remote` همان SHA را نشان داد (ahead 1 / behind 0، بدون Force Push).

## 2. فایل‌های تغییرکرده
`scripts/backup/backup-mongo.sh` (v10.1.3)، `scripts/backup/test-backup-mongo.sh` (بازنویسی)، `docs/PHASE10-BACKUP-LOCAL.md`، `PHASE10-ENCRYPTION-GPG.md`، `PHASE10-BACKUP-ARCHITECTURE.md`، `INFRASTRUCTURE-OPEN-ITEMS.md`، `CLAUDE.md`. (`COLLABORATION-RULES.md` در Repo وجود ندارد؛ طبق متن پرامپت‌ها کار شد.)

## 3. ضعف‌های امنیتی رفع‌شده
| # | ضعف | رفع |
|---|---|---|
| 1 | `GPG_EXPECTED_FINGERPRINT` می‌توانست لنگر اعتماد را عوض کند و ناسازگاری فقط NOTE چاپ می‌کرد | حذف شد؛ ثابت فقط داخل اسکریپت؛ ناسازگاری = شکست سخت قبل از هر دسترسی به DB |
| 2 | `BACKUP_ALLOW_LOCAL_SECRET_KEY=1` بررسی کلید خصوصی را خاموش می‌کرد | حذف شد؛ هیچ Env نمی‌تواند آن را غیرفعال کند |
| 3 | بررسی کلید خصوصی فقط برای همان Recipient و Fail-open در Keyring خراب | کل Keyring (هر هویت)؛ ناموجود/خراب/ناخوانا/دسترسی گشاد/`private-keys-v1.d` غیرعادی = توقف |
| 4 | `DOCKER_BIN`، `GPG_BIN`، `PYTHON_BIN`، `LOCK_DIR` قابل Override بودند (جایگزینی gpg = دور زدن همه چیز) | ثابت شدند (PATH معتبر لازم است) |
| 5 | بازیابی Work Dir فقط به Lock تکیه داشت؛ بدون اثبات مستقل؛ فرزندان بعد از SIGKILL مستند/تست‌نشده | بازیابی با Lock + اسکن `/proc` + رد symlink/مالک خارجی؛ در شک Exit 3 و حفظ Dir |
| 6 | kill فرزندان با `pgrep` (Race) و بدون تأیید مرگ؛ Cleanup می‌توانست فایل را زیر دست Writer جابه‌جا کند | Process Group جدا + TERM/KILL + تأیید نبود اعضای غیر-Zombie قبل از دست‌زدن به فایل؛ در شک: Dir حفظ می‌شود |
| 7 | fallback `rm -rf` روی Work Dir در شکست `mv` | حذف؛ Dir حفظ و در Run بعدی بازیابی می‌شود |
| 8 | SIGHUP هندل نمی‌شد | Exit 129 با همان مسیر امن |

## 4. رفتار Fingerprint
`GPG_RECIPIENT` باید ۴۰ هگز و برابر ثابت `43F38F65C7022C9AA187DCFCCFF200A452586EB0` باشد (حروف کوچک نرمال می‌شود). UID/Key ID کوتاه/ناقص رد. کلید باید Primary با همین Fingerprint، غیرمنقضی/غیرباطل و دارای زیرکلید رمزنگاری باشد؛ بدون Fallback؛ بسته‌های خروجی دقیقاً یک Recipient. `--trust-model always` فقط به‌خاطر همین پین مانده.
**ایزولاسیون تست:** Harness یک کپی موقت با تغییر **دقیقاً یک خط** (ثابت) می‌سازد و این را Assert می‌کند. اسکریپت واقعی حالت تست ندارد؛ در تست با کلید موقت و با Envهای `GPG_EXPECTED_FINGERPRINT`/`NODE_ENV=test`/`TEST_MODE`/`CI` رد می‌شود.

## 5. رفتار حفاظت کلید خصوصی
اثبات نبودن کلید خصوصی در Keyring همین اجرا (home امن؛ `private-keys-v1.d` بدون ورودی؛ بدون `secring.gpg`؛ `--list-secret-keys` موفق و بدون `sec/ssb`) وگرنه توقف. **اثبات نمی‌کند:** نبود کلید در جای دیگر یا افشا نشدن قبلی.

## 6. نتایج تست SIGTERM/SIGKILL
- SIGTERM/SIGINT/SIGHUP (Exit 143/130/129): Docker client، `sleep` و gpg همگی متوقف و Reap شدند، Lock آزاد، رکورد FAILED، Backup سالم بی‌تغییر — **PASS**.
- SIGKILL والد با فرزند زنده: فرزندان زنده ماندند و Lock را نگه داشتند؛ Run جدید رد شد و Work Dir را لمس نکرد (Hash برابر)؛ پس از توقف فرزندان بازیابی امن و Idempotent انجام شد — **PASS**.
- Writer زنده بدون Lock (فایل باز در Work Dir): بازیابی Exit 3، Dir دست‌نخورده، Backup شروع نشد؛ پس از توقف Writer بازیابی شد — **PASS**. symlink و فایل معمولی هم رد شدند — **PASS**.
- Mutation Test: غیرفعال‌کردن اسکن، حذف بررسی کلید خصوصی، و تبدیل Fingerprint به NOTE هر کدام توسط تست‌ها **شناسایی شد**.

## 7. اجرای پیاپی
- Root: **5 اجرای پیاپی موفق** روی کد نهایی (به‌علاوه 3 اجرای قبلی در حین توسعه).
- کاربر غیر-Root (`setpriv`، uid 1000): 2 اجرای موفق؛ **0 Skip**.

## 8. شمارش تست‌ها
- Backup suite: **27 گروه PASS**؛ Root: **1 Skip** (`private-keys-v1.d` با `chmod 000` در Root قابل‌شبیه‌سازی نیست؛ در غیر-Root و در CI اجرا می‌شود و PASS بود).
- `npm test`: 1167 موفق، 3 Skip (Skipهای قبلی پروژه، تغییری نکرده‌اند)؛ 135 فایل موفق، 1 Skip.
- Bash syntax ✅، ShellCheck (warning) ✅، Lint ✅، Typecheck ✅، Build (Env ساختگی CI) ✅، `git diff --check` ✅، Gitleaks 8.30.1 روی Staged ✅ بدون نشت.

## 9. CI برای همین Commit
Run `49257420376` (CI (migration)): **success**. همه Jobها: backup-local، edge، quality، integration، mongo-compose، image — success.

## 10. ریسک‌های باقی‌مانده و NOT VERIFIED
- NOT VERIFIED: اجرا روی VPS (Docker/gpg/Mongo واقعی، Ubuntu 22.04).
- NOT VERIFIED: حالت «Inconclusive» واقعی اسکن `/proc` (Processهای ناخوانا) — فقط منطق و حالت Fail-closed بررسی شد؛ در Sandbox، Root هم به PID 1 دسترسی نداشت و قاعده زمانی لازم شد.
- محدودیت‌ها: Processهای کاربران دیگر اسکن نمی‌شوند (Backup باید با یک کاربر اختصاصی اجرا شود)؛ قاعده زمانی به ساعت سیستم وابسته است؛ `gpg` ممکن است non-dumpable باشد (برای همین قفل ارث‌برده + اسکن هر دو لازم‌اند).
- Exit 3 تا بررسی دستی Backup بعدی را متوقف می‌کند و هشدار خودکار ندارد (Alerting در Phase بعد).
- هنوز ساخته نشده: Upload، Retry، Retention، Restore، Backup تصاویر/تنظیمات، Timer، Alerting.
- Token هر دو Repo در چت قرار گرفته‌اند؛ بعد از اتمام کار Revoke شوند.

**توقف:** طبق دستور، Phase 10.2 و هر عملیات VPS شروع نشد؛ منتظر بازبینی و تأیید.
