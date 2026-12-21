# گزارش پیاده‌سازی: مالکیت رسانه و ایمنی حذف

- تاریخ: 2026-12-22
- مخزن کد: `mohamadpersboy/storefront`
- شاخه: `docker-migration`
- مبنای شروع: `677131f6c850d2da6d8ebe0368e723fe9b7ce577`
- آخرین Commit این مرحله: `49f14ac4b51c6d28e1326d1c165d709a9d15e217`
- نوع کار: تغییر کد و تست؛ فقط روی شاخه مجازشده.

## ۱. نتیجه

اصلاحات مالکیت تصاویر، کنترل ارجاع پیش از حذف و حذف Hardcode دامنه رسانه پیاده‌سازی شد. هیچ تغییری روی `main`، VPS، DNS، داده‌های رسانه‌ای یا تنظیمات Runtime سرور انجام نشد.

## ۲. تغییرات انجام‌شده

### مالکیت و اعتبارسنجی Upload

- تصاویر Product، Bank، Banner، Category، Brand و Notification فقط با پوشه اختصاصی همان بخش پذیرفته می‌شوند.
- جفت `url` و `publicId` باید دقیقاً با هم منطبق باشد و از URL پایه رسانه ساخته شده باشد.
- شناسه جدید باید UUID v4 با پسوند WebP باشد.
- مسیر Review همان کنترل مالکیت جداگانه و پوشه اختصاصی کاربر را حفظ می‌کند.
- تصاویر HTML اعلان نیز فقط از پوشه `notifications` پذیرفته می‌شوند.

### کنترل ارجاع قبل از حذف

- پیش از حذف فیزیکی در `removeMedia` و `removeManyMedia`، ارجاع‌ها بررسی می‌شوند.
- بررسی شامل Collectionهای دارای رسانه و فیلدهای متنی/HTML شناخته‌شده است: Product، Banner، Brand، Category، Review، Bank، Notification، AboutUs، Terms، FAQ و SocialLinks.
- برای Product از Query سطح Collection استفاده شده تا اسناد Soft-deleted نیز در بررسی باقی بمانند.
- اگر بررسی دیتابیس خطا بدهد، حذف انجام نمی‌شود (Fail closed).
- اگر کلید هنوز مرجع داشته باشد، فایل حفظ می‌شود.

### تنظیم دامنه رسانه

- Hardcode در تنظیمات Next Image و اعتبارسنجی تصویر اعلان حذف شد.
- `FTP_PUBLIC_BASE_URL` برای Storage و Build استفاده می‌شود.
- `NEXT_PUBLIC_MEDIA_BASE_URL` برای اعتبارسنجی مشترک Client/Server اضافه شد؛ مقدار آن باید با `FTP_PUBLIC_BASE_URL` یکسان باشد.
- Dockerfile، Workflowهای Build و نمونه‌های Env برای انتقال این مقدار به Build به‌روزرسانی شدند.

## ۳. اعتبارسنجی

CI: [اجرای کامل Workflow](https://github.com/mohamadpersboy/storefront/actions/runs/50902805723)

| Gate | وضعیت |
|---|---|
| ESLint | موفق |
| TypeScript | موفق |
| Unit Tests | ۱۱۸۰ موفق، ۳ مورد Skip، صفر شکست |
| Next.js Build | موفق |
| Secret Scan | موفق |
| Integration | موفق |
| Edge | موفق |
| Mongo Compose | موفق |
| Backup-local | موفق |
| Docker Build | موفق |
| Trivy Scan و Gate | موفق |
| Runtime Smoke | موفق |
| F3 Image-cache Volume | موفق |
| نصب وابستگی‌های E2E و Playwright | موفق |
| E2E smoke روی Image واقعی | موفق |
| ISR / ISR_STRICT روی Image واقعی و MongoDB واقعی | در حال اجرا هنگام به‌روزرسانی گزارش؛ هنوز نتیجه نهایی ثبت نشده |
| Cron + warm-up و انتشار GHCR | در صف؛ وابسته به تکمیل ISR |

## ۴. محدوده‌ای که عمداً اجرا نشد

- Local Storage Driver و Adapter جدید پیاده‌سازی نشد.
- Nginx/VHost، Mountها، Docker Compose Runtime و فایل‌های VPS تغییر نکردند.
- انتقال فایل از ParsPack، Sync، Backup/Restore و DNS انجام نشد.
- روی `main` Commit یا Merge انجام نشد.

## ۵. محدودیت باقی‌مانده

کنترل ارجاع به‌تنهایی در برابر Race بین بررسی ارجاع و ایجاد هم‌زمان رکورد اتمیک نیست. مطابق طرح نهایی، انتقال فایل به `trash` و نگهداری ۳۰روزه باید در مرحله بعد اضافه شود؛ تا آن زمان این کنترل کاهش ریسک است، نه جایگزین Trash.

## ۶. نتیجه نهایی این مرحله

تغییرات کد و تست‌های اصلی موفق‌اند. Docker Build، Trivy، Runtime Smoke، F3 Volume و E2E موفق‌اند. فقط ISR/ISR_STRICT هنوز در حال اجراست؛ Cron و انتشار GHCR تا تکمیل آن در صف مانده‌اند. بنابراین Gate نهایی Image هنوز بسته نشده است.
