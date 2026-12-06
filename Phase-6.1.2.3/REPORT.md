# گزارش کامل Phase 6.1.2.3 — Restore File-Based Test Coverage

## Git
- مخزن storefront: Branch `docker-migration`، HEAD قبل و بعد `fce023e`. هیچ Commit، Push یا Merge انجام نشد. سه فایل Untracked.
- این پوشه فقط در مخزن Carpet-reports است. `main` در storefront تغییر نکرد. روی VPS هیچ دستوری اجرا نشد.

## SHA256 (فایل‌های تست‌شده نهایی)
```
7b31ec72c904376377916f1d05988f8d643f74dd2e47b0af2c8a838b68893628  shanilo-audit.sh
0a56bdfc010e2708fd420dc341e15e9f3332516f5c0ba111763f419dc04cc0cd  test-shanilo-audit.sh
d606b20a403a05aa50b42aa0ac9f149b4fd572cb63e6d9ee02992d530dab6fbb  shanilo-audit-fixture.sh
```
همین فایل‌ها پیش از Push دوباره اجرا و با نسخه تحویل‌داده‌شده مقایسه شدند (`cmp` یکسان). فایل `SHA256SUMS.txt` کنار آن‌هاست.

## تغییرات اصلی
- `AUDIT_ROOTFS` فقط برای تست: همه مسیرهای فایل‌محور از Root جایگزین می‌خوانند. Root نامعتبر، ناقص، نسبی، `/`، Symlink، خالی یا بدون Marker رد می‌شود (exit 2) و هرگز به Host برنمی‌گردد. اولین خط گزارش `TEST MODE:` است.
- `shanilo-audit-fixture.sh` (جدید): درخت فایل، Shimهای دستورهای زنده و Canaryهای ساختگی.
- سیاست Docker: Labelهای Compose فقط با `index` و فقط دو کلید خوانده می‌شوند (باگ ترتیب Label رفع شد). فقط Bind mount، مسیر `..` و look-alike رد، تعارض Carpet/Shanilo = UNKNOWN. هیچ قاعده نام‌محور برنگشت.
- Symlink پوشه گزارش رد می‌شود. پوشه داخل Repository قبل از ساخت رد می‌شود. خروجی کامل Flush می‌شود.
- Diffها: `shanilo-audit.diff` و `test-shanilo-audit.diff` نسبت به `Phase-6.1.2.2/`.

## نتایج
- Bash Syntax: سه فایل OK
- ShellCheck `-S warning` (0.11.0): بدون هشدار
- **189 تست: 189 موفق، 0 ناموفق** (چند اجرای پشت‌سرهم، بدون ناپایداری)
- گروه‌ها: A استاتیک 12، B مسیر/Permission 23، C Secret 39، D طبقه‌بندی 39، E Mongo 16، F سیاست Docker 25، G ایمنی حالت تست 18، H Non-root و نبود ابزار 6، M Mutation 11

## تست‌های قدیمی (۶۶، Commit 1c3484c)
- ۶۱ مورد با معادل معتبر حفظ شد (A 6، B 13، C 13، D 20، E 9).
- ۵ مورد عمداً معکوس شد، چون قاعده نام‌محور رد شده است: Container با پیشوند storefront، Volume، Network، Mongo داخل Container، Socket Mongo داخل Container (همه ⇒ UNKNOWN بدون شواهد).
- هیچ تستی بدون حساب حذف نشد.

## Secret Canary
- ۱۹ Canary ساختگی (`.env`، `authorized_keys`، cron، crontab/Bearer، nginx، `mongod.conf`/keyFile، Argument و Environment در `/proc`، Config.Env، Label، نام Container، URL) و ۱۱ نشانگر ساختاری: هیچ‌کدام در stdout، stderr و گزارش نبود.
- Docker هرگز `Config.Env`، `Config.Cmd` یا `Config.Entrypoint` نخواست (Log فراخوانی + تست استاتیک).
- Mutation (۱۱ مورد) همگی گرفته شدند.

## عدم تغییر فایل‌ها
- هش، Permission، مالک و Symlinkهای Fixture قبل و بعد یکسان است.
- هش `/etc/passwd` و لیست `/etc/cron.d`, `/home`, `/opt` واقعی قبل و بعد یکسان است.
- ردیابی xtrace: هیچ دستور خواندن فایل مسیر واقعی Host نگرفت. (strace نصب نشد؛ اثبات بر پایه xtrace است.)
- گزارش ذخیره‌شده با خروجی چاپ‌شده (stdout+stderr) برابر است.

## اجرای ایزوله
اجرای کامل روی Fixture: exit 0، گزارش 600، Summary: SHANILO 16، CARPET 15، SHARED 8، UNKNOWN 36.

## Secret Scan فایل‌های این پوشه
Token، کلید خصوصی و الگوی `ghp_`/`AKIA` در فایل‌ها نیست. تنها تطابق‌ها دو خط هستند که خودِ Regex تشخیص را در تست دارند (در `test-shanilo-audit.sh` و Diff آن). Canaryهای `ZZCANARY-*` ساختگی‌اند.

## محدودیت‌ها
- Shimها رفتار Docker را شبیه‌سازی می‌کنند. با `docker inspect` واقعی تست نشده.
- `redact` عبارت‌هایی مثل `secret ` را بیش‌ازحد ماسک می‌کند. بی‌خطر است.

## Verification
- Local verification: VERIFIED (Fixture و Shim)
- Ubuntu 22.04: NOT VERIFIED
- VPS execution: NOT VERIFIED
