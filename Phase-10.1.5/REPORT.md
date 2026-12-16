# گزارش Phase 10.1.5 — انتقال Trust Anchor GPG به `BACKUP_GPG_FINGERPRINT`

Repository: `mohamadpersboy/storefront` — Branch: `docker-migration` — Commit: `5121276944dad62062de64cc207cd4386aabacf5`
دامنه: فقط کد، تست و مستندات Repository. VPS، Staging، Production، Backup/Restore واقعی و Keyring واقعی **لمس نشد**. به `main` Commit یا Push نشد (`main` همچنان `10ff0f6`).

## ۱. فایل‌های تغییرکرده
- `scripts/backup/backup-mongo.sh` (نسخه 10.1.5)
- `scripts/backup/test-backup-mongo.sh`
- `docs/PHASE10-ENCRYPTION-GPG.md`، `docs/PHASE10-BACKUP-LOCAL.md`، `docs/PHASE10-BACKUP-ARCHITECTURE.md`
- `CLAUDE.md` (بخش جدید Phase 10.1.5 و علامت «تاریخی» روی دو خط قدیمی)
- `verify-local-backup.sh`: **بدون تغییر** (بررسی آفلاین است؛ Pin اختیاری `EXPECTED_GPG_FINGERPRINT` دارد و Trust Anchor رمزنگاری نیست).

## ۲. خلاصه تغییرات امنیتی
- Fingerprint فقط از `BACKUP_GPG_FINGERPRINT` خوانده می‌شود. ثابت `APPROVED_GPG_FINGERPRINT` حذف شد. هیچ Fingerprint ۴۰-Hex در کد اجرایی نیست.
- فقط ۴۰ Hex کامل. حروف کوچک به بزرگ تبدیل می‌شود. خالی، ناقص، طولانی، Key ID، UID، ایمیل، فاصله، `0x`، گیومه و خط جدید رد می‌شود.
- Fingerprint **زیرکلید** رد می‌شود (فقط کلید اصلی).
- هیچ Fallback. `GPG_RECIPIENT` حذف شد و اگر تعریف باشد، اسکریپت **شکست می‌خورد** (هرگز خوانده نمی‌شود). هر آرگومان CLI باعث Exit 1 می‌شود.
- همه بررسی‌ها قبل از هر فراخوانی `docker` و دسترسی به دیتابیس.
- **رفع یک شکاف واقعی:** کلید **Disabled** قبلاً پذیرفته می‌شد (Validity آن `u` می‌ماند). حالا رد می‌شود. این با Mutation Test ثابت شد (بدون این بررسی، اجرا با `rc=0` تمام شد).
- بررسی کلید خصوصی، قفل، Recovery و بقیه اعتبارسنجی‌های قبلی **بدون ضعیف‌شدن** باقی ماندند (۳۸ گروه قبلی همه سبز).

## ۳. تست‌ها
| گروه | نتیجه |
|---|---|
| `test-backup-mongo.sh` (خط پایه قبل از تغییر) | 38 گروه PASS، 0 Skip |
| `test-backup-mongo.sh` (بعد از تغییر) | **39 گروه PASS، 0 Skip** |
| Shell Syntax (`bash -n`) و ShellCheck 0.9.0 (سطح warning) | PASS |
| `verify-local-backup.sh` (گروه 21: Tamper، فایل اضافه، Fingerprint نادرست) | PASS |
| Vitest (Regression، Node 22) | 1167 PASS، 3 Skip (همان ۳ تست Cart که در Integration واقعی اجرا می‌شوند) |
| ESLint / TypeScript / `next build` | PASS / PASS / PASS |
| `git diff --check` | PASS |
| اسکن Secret روی فایل‌های تغییرکرده (Private Key، Token، الگوهای Secret) | 0 یافته |

سناریوهای جدید (اسکریپت واقعی و دست‌نخورده، `GNUPGHOME` موقت، GnuPG 2.4.4 واقعی):
متغیر ناموجود/خالی؛ ۳۹/۴۱/۸۰ کاراکتر؛ Key ID کوتاه و بلند؛ UID و ایمیل؛ غیر-Hex؛ فاصله؛ `0x`؛ خط جدید؛ حروف کوچک و مخلوط؛ کلید ناشناخته؛ Fingerprint زیرکلید؛ کلید Expired، Revoked (با Revocation Certificate واقعی)، Disabled، بدون کلید رمزنگاری، زیرکلید Expired؛ کلید اصلی امضا + زیرکلید رمزنگاری؛ انتخاب Recipient بین A و B در یک Keyring (هر Archive فقط با Private Key خودش باز می‌شود)؛ بی‌اثر بودن متغیرهای `APPROVED_*`، `*_EXPECTED_*`، پرچم تست/CI؛ رد `GPG_RECIPIENT` و آرگومان CLI؛ ثبت اینکه **هیچ فراخوانی Docker** قبل از رد Fingerprint رخ نداده؛ Keyring میزبان فقط عمومی است و نمی‌تواند خروجی خودش را رمزگشایی کند.

**Mutation Test** (۵ نسخه تضعیف‌شده اسکریپت؛ هر پنج باید شکست بخورد، و خوردند): حذف بررسی Disabled، حذف بررسی آرگومان، حذف Normalize، افزودن Fallback، شل‌کردن Regex.

## ۴. VERIFIED / NOT VERIFIED / UNKNOWN
**VERIFIED** (با اجرا): موارد بخش ۳؛ نبود Fingerprint قدیمی در کد اجرایی؛ Push (Local SHA = Remote SHA).
**NOT VERIFIED:**
- CI روی GitHub برای Commit `5121276`: هنگام نوشتن این گزارش `in_progress` بود.
- Gateهای محلی روی Node 22 اجرا شدند، نه Node 24 (`engines`). CI روی Node 24 است.
- نصب کلید عمومی جدید و تعریف `BACKUP_GPG_FINGERPRINT` روی VPS (انجام نشد).
- اجرا با Docker/Mongo/GPG واقعی روی Ubuntu 22.04؛ Restore با Private Key جدید.
- درستی Fingerprint جدید (`8132B5D3…65EA`) فقط ادعای مالک است؛ در این کار با کلید واقعی مقایسه نشد.
**UNKNOWN:** تاریخ انقضای کلید جدید.

## ۵. ریسک‌های باقی‌مانده
- **جابه‌جایی ریسک:** Pin قبلاً به Review کد وابسته بود. حالا به یکپارچگی EnvironmentFile و Keyring (`GNUPGHOME`) وابسته است. اسکریپت نمی‌تواند منبع مقدار را اثبات کند. باید مالک `root` و غیرقابل‌نوشتن برای کاربر Backup باشد.
- Backup قدیمی Staging فقط با Private Key **قدیمی** باز می‌شود. این کلید را نگه دار.
- `--trust-model always` عمداً مانده (Pin با Fingerprint کامل).
- تست‌های Fault-Injection روی Helper Library هنوز از کپی بایت‌به‌بایت یکسان اسکریپت استفاده می‌کنند (با `cmp` تأیید می‌شود). اسکریپت هیچ Override برای مسیر Helper ندارد.

## ۶. Fingerprintها
- جدید (Trust Anchor در مستندات): `8132B5D30CB1C4703B347E74EC64C9C8AE2A65EA`
- قدیمی (فقط مستندات تاریخی؛ Backup قبلی Staging): `43F38F65C7022C9AA187DCFCCFF200A452586EB0`
جست‌وجوی نهایی: قدیمی فقط در `CLAUDE.md` (دو خط تاریخی + بخش جدید) و `docs/PHASE10-ENCRYPTION-GPG.md` باقی است.

## ۷. اقدام بعدی برای VPS (اجرا **نشده**؛ نیازمند تأیید جدا)
1. تأیید مستقل Fingerprint جدید (مقایسه روی دستگاه مالک).
2. Import فقط کلید **عمومی** در Keyring سرویس.
3. ساخت EnvironmentFile (`root`، غیرقابل‌نوشتن برای کاربر Backup) با `BACKUP_GPG_FINGERPRINT`.
4. اجرای آزمایشی روی Staging، سپس Restore آزمایشی با Private Key جدید.
