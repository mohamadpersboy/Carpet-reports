# گزارش Phase 6.1.2.2 — Integrate Rewritten Shanilo Audit Scripts

- Branch: docker-migration، HEAD مخزن storefront: fce023e (بدون Commit)
- فایل‌ها در این پوشه‌اند. نسخه قبلی (۶۶ تستی) در `scripts/vps/` همین مخزن است و دست نخورده.
- نسخه جدید: ۸۱ تست موفق، ۰ ناموفق. ShellCheck بدون هشدار. اجرای کامل محلی با `--no-du` موفق.
- Mutation test: ۷ تغییر عمدی همگی توسط تست‌ها گرفته شدند.

## اصلاحات نسبت به فایل پیوست
- ShellCheck خطای Syntax داشت (Regex خط ۲۸۹). رفع شد.
- باگ Compose: `working_dir` در Docker واقعی با Labelهای بعدی مخلوط می‌شد. اکنون با `index` خوانده می‌شود.
- فقط Bind mount، مسیر با `..` رد می‌شود، تعارض Carpet/Shanilo = UNKNOWN.
- پوشه گزارش Symlink رد می‌شود. پوشه داخل Repository قبل از ساخت رد می‌شود. Flush کامل خروجی.

## پوشش قدیمی که در نسخه جدید نیست (NOT restored)
نسخه قبلی گروه‌های D و E با درخت ریشه ساختگی داشت: cron، crontab، nginx، پوشه‌ها، SHARED با Package، Network/Volume، cgroupfs، نبود mongod.conf. این موارد در نسخه جدید تست مستقیم ندارند. تصمیم برگرداندن آن‌ها با کاربر است.

## Verification
- Local: VERIFIED (Fixture ساختگی)
- Ubuntu 22.04: NOT VERIFIED
- VPS: NOT VERIFIED (اجرا نشد)
