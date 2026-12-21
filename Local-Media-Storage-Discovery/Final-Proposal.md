# پیشنهاد نهایی: رسانه روی VPS

تاریخ: 2026-12-22 | مبنا: `docker-migration` @ `677131f` | وضعیت: **پیشنهاد؛ چیزی پیاده‌سازی نشده**

## ۱. تصمیم
انتقال تأیید می‌شود و **بهترین زمانش قبل از Cutover است**.
`main` هنوز از Cloudinary استفاده می‌کند و مسیر ParsPack فقط روی `docker-migration` است (VERIFIED). پس سایت زنده به ParsPack وابسته نیست.
**شرط:** تأیید شود که فایل‌های ParsPack و DB روی VPS فقط آزمایشی‌اند (NOT VERIFIED). در این حالت اسکریپت انتقال، Sync معکوس و دوره دونسخه‌ای لازم نیست. اگر داده واقعی هست، قبل از DNS باید کپی با مقایسه SHA-256 انجام شود.

## ۲. معماری
```
App (UID 1001) --rw--> /opt/storefront/media/{public,tmp,trash}
Nginx (UID 101) --ro--> /opt/storefront/media/public --> https://media.saghatchi.ir
```
- `/opt/storefront` با چیدمان فعلی پروژه یکسان است.
- `tmp` و `trash` بیرون از وب‌روت‌اند. همه روی یک Filesystem (Rename اتمیک). کل `media` با یک Mount به App داده می‌شود.
- دامنه و Key فعلی ثابت می‌مانند. DB تغییر نمی‌کند.
- Adapter: `put`، `read`، `stat`، `list`، `trash`، و `url` (بدون I/O). `exists` لازم نیست؛ `stat` کافی است. `list` برای Orphan و Manifest لازم است.
- `MEDIA_DRIVER=ftp|local`. S3 بعداً با همان Key.

## ۳. ایمنی حذف (قبل از همه)
1. هنگام ذخیره رکورد: `url == mediaUrl(publicId)` و پوشه مجاز همان موجودیت.
2. قبل از حذف: بررسی ارجاع در همه Collectionها، شامل HTML.
3. حذف فیزیکی فوری نباشد. فایل به `trash` برود و بعد از ۳۰ روز با Job پاک شود.
4. تست: کاربر یک بخش نتواند تصویر بخش دیگر را حذف کند.

بررسی ارجاع به‌تنهایی Race دارد. `trash` خطا را قابل‌برگشت می‌کند.

## ۴. Nginx
- Virtual Host مستقل رسانه، SSL، `root` (نه `alias`)، فقط GET/HEAD، فقط الگوی `folder/uuid.webp`، `disable_symlinks on`، `nosniff`، Cache immutable، بدون autoindex.
- دامنه رسانه از Env خوانده شود (`next.config.ts` و `links.ts` امروز Hardcode هستند).
- Staging: زیردامنه `media-staging.saghatchi.ir` و پوشه `/opt/storefront-staging/media`. هیچ پوشه مشترکی با Production.
- `/_next/image` باید دامنه عمومی همان سرور را دریافت کند. این تست لازم است (NOT VERIFIED).
- `deploy.sh` فقط App را بالا می‌آورد؛ Nginx با `edge.sh` به‌روز شود.

## ۵. Backup و Restore
- نسخه روی همان دیسک Backup نیست.
- **ParsPack = Mirror داخلی** (در قطعی اینترنت بین‌الملل کار می‌کند؛ سقف ۱۰GB). Job شبانه فقط فایل جدید اضافه می‌کند و حذف نمی‌کند.
- **Google Drive = آرشیو** با کد موجود `bk/images.py`.
- فرمان Restore کامل به پوشه ایزوله، با تعداد و SHA-256 همه فایل‌ها. `sample_verify` کافی نیست.
- مستندات متناقض اصلاح شوند (`PHASE10-BACKUP-ARCHITECTURE.md` حتی در خودش دو وضعیت دارد).
- تصمیم حریم خصوصی: تصویر حذف‌شده نظر در آرشیو Append-only باقی می‌ماند.

## ۶. دیسک
رسانه و MongoDB روی یک دیسک‌اند. هشدار در ۷۰٪ و ۸۵٪. رد Upload وقتی فضای آزاد کمتر از ۱۰GB است. سقف برای کش تصاویر Next.

## ۷. Rollback
- اول Release دارای Adapter با `MEDIA_DRIVER=ftp` منتشر شود. بعد فقط Env به `local` تغییر کند. Release دوم هم منتشر شود تا Image قبلی Driver محلی داشته باشد.
- از آن پس Rollback کد، رسانه را عوض نمی‌کند. DNS برنمی‌گردد.
- قبل از Cutover: برگشت به FTP با DNS و `MEDIA_DRIVER=ftp` و آپلود دوباره فایل‌های آزمایشی.
- خرابی دیسک: Restore از Mirror یا Drive.

## ۸. مراحل و دروازه‌ها
| مرحله | کار | دروازه |
|---|---|---|
| 0 | شمارش فایل‌ها و ارجاع‌ها؛ فضای دیسک | آزمایشی بودن تأیید شود |
| 1 | ایمنی حذف و دامنه از Env | تست امنیتی سبز |
| 2 | Adapter + Driver محلی + Contract test | Lint، Typecheck، Test، Build |
| 3 | Staging ایزوله + Nginx | Upload، Recreate، امنیت مسیر، `/_next/image` |
| 4 | Mirror، آرشیو، Restore کامل | ۱۰۰٪ Hash برابر |
| 5 | فعال‌سازی روی VPS با تأیید مالک | Smoke test و تمرین Rollback |
| 6 | پایش ۷ روز | بدون 404 و هشدار |

## ۹. نسبت به پیشنهاد ChatGPT
- **موافق:** Local + Adapter، Nginx مستقل، اولویت امنیت حذف و Restore.
- **تکمیل:** `trash`، `list`، دامنه Hardcode، Staging، Mirror داخلی، محافظ دیسک.
- **تغییر:** Rollback تعیین‌تکلیف شد. انتقال قبل از Cutover ساده‌تر است. مسیر `/opt/storefront/media` به‌جای `/var/lib/storefront/media` (دومی امروز برای State مربوط به Cron استفاده می‌شود).
- ادعاهای ChatGPT درباره وضعیت زنده VPS (ReadonlyRootfs و فضای آزاد) در این بررسی تأیید نشدند.
