# Phase 10.1.5 — گزارش تفصیلی چرخش کلید و اعتبارسنجی Restore دیتابیس Staging

- **تاریخ اجرا:** 2026-12-17
- **وضعیت این گزارش:** ثبت شواهد اجرای موفق Restore آزمایشی در محیط ایزوله
- **محیط هدف Restore:** کانتینر مستقل Docker؛ هرگز Production نیست
- **محدوده:** کلید جدید GPG، تهیه Backup تازه Staging، انتقال و رمزگشایی آرشیو، Dry Run، Restore واقعی و اعتبارسنجی Collectionها و Indexها
- **مبنای گزارش:** خروجی‌های فرمان‌هایی که کاربر در همین نشست اجرا و ارائه کرده است. مواردی که در این گزارش VERIFIED نامیده شده‌اند فقط به همان شواهد محدودند.

---

## 1. خلاصه اجرایی

در این مرحله یک Backup تازه از دیتابیس Staging تهیه شد، با کلید عمومی جدید GPG رمزنگاری شد، به لپ‌تاپ منتقل و با کلید خصوصی نگهداری‌شده روی لپ‌تاپ رمزگشایی شد. سپس آرشیو رمزگشایی‌شده به کانتینر MongoDB ایزوله منتقل شد.

Dry Run با موفقیت آرشیو را باز کرد و Namespaceها و Metadata مجموعه‌ها را شناسایی کرد. پس از بررسی خالی‌بودن دیتابیس مقصد، Restore واقعی با `--oplogReplay` و `--stopOnError` اجرا شد. ابزار ۴ سند را بدون خطای درج بازیابی کرد و Indexها را ساخت. در بررسی پس از Restore، هر ۱۱ Collection موجود بودند و فرمان `validate({full:true})` برای هر ۱۱ مورد `ok: 1`، `valid: true` و آرایه خطای خالی گزارش کرد.

**نتیجه محدود و دقیق:** Restore آرشیو Staging در محیط ایزوله از نظر بازشدن آرشیو، بازیابی اسناد موجود، ساخت Indexها و اعتبار ساختاری Collectionهای بازیابی‌شده موفق بود. این نتیجه به‌تنهایی تکمیل کل سامانه Backup یا اثبات بازیابی از مقصدهای خارجی را ثابت نمی‌کند.

## 2. کلید رمزنگاری جدید

### 2.1 مشخصات کلید

- UID: `Carpet Backup Encryption 2 <persboy.dev@gmail.com>`
- الگوریتم: RSA 4096
- تاریخ ایجاد: 2026-12-17
- انقضا: 2029-12-17
- Fingerprint کلید اصلی: `C8508888BD4E3E67D27F057EA14EFC60311CE830`
- شناسه کلید اصلی: `A14EFC60311CE830`
- Fingerprint زیرکلید رمزنگاری: `F414FB7FA11ED9F918E9000B2BA9A76EA7F20917`
- شناسه زیرکلید رمزنگاری: `2BA9A76EA7F20917`

### 2.2 محل نگهداری و Preflight

- کلید خصوصی روی لپ‌تاپ کاربر نگهداری می‌شود و روی VPS قرار نگرفته است.
- کلید عمومی روی VPS به Keyring مربوط به `carpet-backup` وارد شد.
- Preflight روی VPS این نتایج را نشان داد:
  - `PUBLIC_KEY_RECORDS=1`
  - `SUBKEY_RECORDS=1`
  - `SECRET_KEY_RECORDS=0`
  - `PREFLIGHT_KEY_CHECK=SUCCESS`
- SHA-256 فایل کلید عمومی روی VPS:
  `84e6d245615a79a7a31ab9cffeabb3718548e6f22c6de97e579bf0e11028692a`
- آزمون محلی رمزنگاری/رمزگشایی موفق گزارش شد.

**نتیجه:** حضور کلید عمومی جدید و نبود Secret Key روی VPS در زمان Preflight تأیید شده است. حذف کلیدهای قدیمی انجام نشده و نباید تا تکمیل معیارهای مهاجرت انجام شود.

## 3. Backup تازه Staging

- سرویس: `storefront-backup-staging.service`
- Backup ID: `20261217T165230Z-5de5dd49`
- مسیر روی VPS:
  `/opt/storefront/backups/staging/2026/12/17/20261217T165230Z-5de5dd49`
- نتیجه سرویس:
  - `Result=success`
  - `ExecMainCode=0`
  - `ExecMainStatus=0`
  - `ActiveState=inactive`
  - `SubState=dead`
- وضعیت ثبت‌شده در نتیجه Backup:
  - `BACKUP_RESULT=LOCAL_COMPLETE`
  - `ENVIRONMENT=staging`
  - `LOCAL_STATUS=SUCCESS`
  - `OVERALL_STATUS=PENDING`
  - `REMOTE_STATUS=PENDING`

### 3.1 Manifest و رمزنگاری

Manifest از Schema Version 2 استفاده می‌کند و موارد زیر را ثبت کرده است:

- `encryption.status=ENCRYPTED`
- `recipient_fingerprint=C8508888BD4E3E67D27F057EA14EFC60311CE830`
- `single_recipient_verified=true`
- `private_key_present_on_host=false`

Packet inspection شناسه زیرکلید رمزنگاری `2BA9A76EA7F20917` و بسته داده رمزنگاری‌شده با MDC را نشان داد.

SHA-256 آرشیو رمزنگاری‌شده `mongo.archive.gz.gpg`:

`8d1ecdd56272530237392608e100a51f88deb2268dcd41f90e0b080b9cfe2611`

SHA-256های ثبت‌شده در فایل SHA256SUMS:

| فایل | SHA-256 |
|---|---|
| `mongo.archive.gz.gpg` | `8d1ecdd56272530237392608e100a51f88deb2268dcd41f90e0b080b9cfe2611` |
| `manifest.json` | `b8227aa1785f1fdb8ff7f0e735c3c6d83e85255263600006f31fcd6192072ae4` |
| `databases.json` | `975ec43db8f3d282979309db6658f5f9c0f0fd5d6a44e35d1a75b1d0e8f28e55` |
| `status.json` | `62da9d621ce8c23ca381bb6149eda1dac009b3440699e6df385c1631eaafc76b` |

**تذکر مهم:** Hash بالا متعلق به فایل رمزنگاری‌شده با پسوند `.gpg` است و نباید با Hash فایل رمزگشایی‌شده `mongo.archive.gz` مقایسه شود؛ این دو فایل در مراحل متفاوت پردازش قرار دارند.

## 4. انتقال، رمزگشایی و سلامت GZIP

### 4.1 کپی رمزنگاری‌شده

- کپی انتقالی VPS:
  `/home/carpetadmin/Carpet-Restore-Transfer/mongo.archive.gz.gpg.20261217`
- کپی ویندوز:
  `C:\Users\Mohamad Persboy\Carpet-Restore-Test\mongo.archive.gz.gpg.20261217`
- SHA-256 فایل انتقالی با Hash آرشیو رمزنگاری‌شده برابر بود.

### 4.2 رمزگشایی

- فایل رمزگشایی‌شده روی ویندوز:
  `C:\Users\Mohamad Persboy\Carpet-Restore-Test\mongo.archive.gz`
- اندازه ثبت‌شده: 3039 بایت
- GPG زیرکلید گیرنده را با شناسه `2BA9A76EA7F20917` شناسایی کرد.
- آزمون Integrity با .NET GzipStream موفق گزارش شد: `GZIP_INTEGRITY=SUCCESS`.

بررسی Header پس از Decompress، ساختار آرشیو MongoDB را نشان داد؛ از جمله Namespace `carpet_staging.orders`، اطلاعات Index و نسخه MongoDB `8.0.4`. این Header inspection به‌تنهایی جایگزین Restore کامل نیست.

### 4.3 انتقال به کانتینر ایزوله

- مبدأ: فایل رمزگشایی‌شده روی ویندوز
- مقصد: `/tmp/mongo.archive.gz` داخل کانتینر
- SHA-256 فایل در کانتینر:
  `66b47fbb2bfd6e2b25701beba9fd8320d001083fa355224ed6911de58fa170f6`
- SHA-256 فایل مبدأ ویندوز دقیقاً برابر بود.

**نتیجه:** یکسان‌بودن Hash مبدأ و مقصد انتقال فایل رمزگشایی‌شده VERIFIED است.

## 5. محیط Restore ایزوله

- نام کانتینر: `carpet-restore-isolated-20261217`
- Image: `mongo:8.0.4`
- MongoDB داخل کانتینر: `8.0.4`
- Replica Set: `rs0`، تک‌عضوی
- mongorestore داخل کانتینر: `100.11.0`
- mongodump مبدأ Backup: `100.11.0`
- Volume دیتابیس: `carpet-restore-isolated-db-20261217`
- Volume تنظیمات: `carpet-restore-isolated-config-20261217`
- Network: `carpet-restore-isolated-net-20261217`
- شبکه در بررسی قبلی `Internal=true` گزارش شد.
- هیچ Host Port برای MongoDB منتشر نشده بود.
- کانتینر از طریق `mongosh hello` به‌عنوان Primary قابل نوشتن Replica Set تأیید شد.

کانتینر در میانه کار یک بار متوقف شد. Exit Code برابر 255 و OOMKilled برابر false بود؛ علت توقف مشخص نشد. پس از تأیید کاربر، همان کانتینر Restart شد و سلامت Replica Set مجدداً بررسی شد. علت توقف همچنان UNKNOWN است.

**مرز ایمنی:** Restore با `docker exec` در همان کانتینر ایزوله انجام شد. این گزارش هیچ اتصال یا Restore به MongoDB محلی ویندوز روی `127.0.0.1:27017` یا Production را ثبت نمی‌کند.

## 6. Dry Run

فرمان اجراشده:

```powershell
docker exec carpet-restore-isolated-20261217 mongorestore --dryRun --verbose --gzip --archive=/tmp/mongo.archive.gz
```

خروجی Dry Run موارد زیر را شناسایی کرد:

- ۱۱ Collection زیر `carpet_staging`:
  `orders`, `banners`, `aboutus`, `amazingoffers`, `contactus`, `sociallinks`, `colors`, `brands`, `categories`, `products`, `shippingsettings`
- Namespace مربوط به `.oplog`
- Metadata مربوط به `admin.system.users`، `admin.system.roles` و `admin.system.version`

خروجی نهایی Dry Run:

- `dry run completed`
- `0 document(s) restored successfully`
- `0 document(s) failed to restore`

صفر بودن اسناد بازیابی‌شده در Dry Run رفتار مورد انتظار است؛ این حالت صرفاً خواندن/تحلیل آرشیو را انجام می‌دهد و Restore واقعی نیست.

## 7. وضعیت مقصد پیش از Restore واقعی

پیش از Restore، نام Collectionهای دیتابیس مقصد با این فرمان بررسی شد:

```powershell
docker exec carpet-restore-isolated-20261217 mongosh --quiet --eval "printjson(db.getSiblingDB('carpet_staging').getCollectionNames())"
```

خروجی:

```text
[]
```

بنابراین دیتابیس `carpet_staging` در محیط ایزوله پیش از Restore هیچ Collection موجودی نداشت.

## 8. Restore واقعی

فرمان اجراشده توسط کاربر:

```powershell
docker exec carpet-restore-isolated-20261217 mongorestore --gzip --archive=/tmp/mongo.archive.gz --oplogReplay --stopOnError
```

زمان شروع ثبت‌شده در خروجی: `2026-12-17T19:11:28Z`.

مشاهدات:

- Metadata مربوط به ۱۱ Collection خوانده شد.
- هر ۱۱ Collection پردازش و Restore شدند.
- چهار سند در چهار Collection بازیابی شدند:
  - `contactus`: یک سند
  - `shippingsettings`: یک سند
  - `sociallinks`: یک سند
  - `aboutus`: یک سند
- هفت Collection دیگر در Backup سندی نداشتند و با صفر سند و صفر خطا پردازش شدند.
- پیام `replaying oplog` ثبت شد.
- نتیجه Oplog: `applied 0 oplog entries`.
- Indexهای تعریف‌شده در Metadata ایجاد شدند.
- پایان فرمان:
  `4 document(s) restored successfully. 0 document(s) failed to restore.`

**تفسیر Oplog:** مسیر Oplog Replay اجرا شد و خطایی در خروجی گزارش نشد، اما صفر ورودی اعمال شد. بنابراین این آزمون، Replay موفق تعداد قابل‌توجهی از رویدادهای Oplog را اثبات نمی‌کند.

پیام‌های `don't know what to do with subdirectory` برای نام‌های `carpet_staging`، رشته خالی و `admin` در ابتدای خروجی ظاهر شدند؛ ابزار پس از آن‌ها Metadata، اسناد و Indexها را پردازش کرد و عملیات با صفر خطای درج پایان یافت. این پیام‌ها در این اجرای ثبت‌شده مانع Restore نشدند.

## 9. اعتبارسنجی پس از Restore

### 9.1 شمارش Collection و اسناد

فرمان شمارش و استخراج نام Indexها پس از Restore اجرا شد. نتیجه:

| Collection | تعداد سند |
|---|---:|
| `contactus` | 1 |
| `shippingsettings` | 1 |
| `sociallinks` | 1 |
| `aboutus` | 1 |
| `orders` | 0 |
| `banners` | 0 |
| `amazingoffers` | 0 |
| `brands` | 0 |
| `categories` | 0 |
| `products` | 0 |
| `colors` | 0 |
| **مجموع** | **4** |

این شمارش با لاگ Restore سازگار است.

### 9.2 Indexها

مشخصات Indexها با `getIndexes()` از دیتابیس بازیابی‌شده خوانده شدند. نتایج کلیدی:

- `orders.orderNumber_1`: مقدار `unique: true`
- `products.slug_1`: مقدار `unique: true`
- `categories.slug_1`: مقدار `unique: true`
- `brands.slug_1`: مقدار `unique: true`
- `colors.name_1`: مقدار `unique: true`
- Text Index محصولات:
  - نام: `title_text`
  - `textIndexVersion: 3`
  - وزن: `title: 1`

Indexهای دیگر نیز در خروجی شامل کلیدهای مورد انتظار بودند:
- orders: `customer_1`، `status_1`
- products: `category_1`، `brand_1`، `status_1`، `sortOrder_1`، `deletedAt_1`
- categories: `parentId_1`
- amazingoffers: `productId_1`، `variantId_1`، `endAt_1`

### 9.3 اعتبار ساختاری Collectionها

فرمان زیر برای تمام Collectionهای دیتابیس اجرا شد:

```javascript
const d = db.getSiblingDB('carpet_staging');
for (const n of d.getCollectionNames()) {
  const r = d.runCommand({ validate: n, full: true });
  printjson({
    collection: n,
    ok: r.ok,
    valid: r.valid,
    errors: r.errors,
    warning: r.warning,
    nrecords: r.nrecords,
    nIndexes: r.nIndexes
  });
}
```

نتیجه برای هر ۱۱ Collection:

- `ok: 1`
- `valid: true`
- `errors: []`

تعداد رکوردهای فیزیکی گزارش‌شده نیز با شمارش اسناد سازگار بود:
- چهار Collection دارای یک رکورد
- هفت Collection دارای صفر رکورد

**نتیجه:** ۱۱ از ۱۱ Collection از نظر اعتبار ساختاری MongoDB معتبر گزارش شدند.

## 10. ماتریس شواهد و وضعیت

| معیار | وضعیت | توضیح |
|---|---|---|
| ایجاد و استفاده از کلید عمومی جدید | VERIFIED | Preflight موفق |
| نبود کلید خصوصی روی VPS | VERIFIED | Secret key records برابر صفر |
| رمزنگاری آرشیو Staging | VERIFIED | Manifest و packet inspection |
| انتقال کپی رمزنگاری‌شده | VERIFIED | SHA-256 برابر |
| رمزگشایی روی لپ‌تاپ | VERIFIED | GPG فایل را رمزگشایی کرد |
| سلامت GZIP | VERIFIED | GZIP_INTEGRITY=SUCCESS |
| انتقال فایل رمزگشایی‌شده به کانتینر | VERIFIED | SHA-256 مبدأ و مقصد برابر |
| Dry Run | VERIFIED | آرشیو و Metadata خوانده شدند |
| خالی‌بودن دیتابیس مقصد پیش از Restore | VERIFIED | خروجی آرایه خالی |
| Restore واقعی | VERIFIED | ۴ سند، صفر خطای درج |
| ایجاد Indexها | VERIFIED | getIndexes خروجی واقعی ارائه کرد |
| حفظ Unique و Text Indexهای مهم | VERIFIED | ویژگی‌ها از دیتابیس خوانده شدند |
| اعتبار ساختاری Collectionها | VERIFIED | ۱۱/۱۱ معتبر |
| Replay واقعی Oplogهای غیرصفر | NOT VERIFIED | صفر ورودی اعمال شد |
| تطابق کامل محتوای سندها با مبدأ | NOT VERIFIED | مقایسه مستقیم با دیتابیس مبدأ انجام نشده |
| بازیابی از ParsPack | NOT VERIFIED | آرشیو Restore شده از کپی محلی انتقال بود |
| بازیابی از Google Drive | NOT VERIFIED | مقصد خارجی هنوز PENDING |
| بازیابی تصاویر | NOT VERIFIED | تست تصاویر و checksum انجام نشده |
| آزمون کلید پشتیبان مستقل | NOT VERIFIED | بازیابی از نسخه پشتیبان مستقل کلید اثبات نشده |
| تکمیل کل Phase 10 | NOT VERIFIED | سایر اجزای طراحی هنوز باز هستند |

## 11. محدودیت‌ها و موارد باز

این تست نباید بیش از شواهد موجود تفسیر شود:

1. فایل Restore از مسیر محلی/انتقالی استفاده شد؛ دانلود مجدد از ParsPack یا Google Drive در این تست انجام نشد.
2. تطابق کامل اسناد با دیتابیس مبدأ، به‌صورت رکوردبه‌رکورد یا با شمارش مرجع هم‌زمان اثبات نشده است.
3. صفر بودن تعداد اسناد در هفت Collection صرفاً وضعیت همین آرشیو را نشان می‌دهد؛ بدون مقایسه با وضعیت مبدأ نمی‌توان آن را کامل یا ناقص دانست.
4. صفر Oplog اعمال‌شده، آزمون Replay با رویدادهای واقعی را پوشش نمی‌دهد.
5. Restore تصاویر و تطبیق Hash آن‌ها انجام نشده است.
6. کانتینر یک بار با Exit Code 255 متوقف شد؛ علت آن UNKNOWN باقی مانده است.
7. وضعیت `OVERALL_STATUS=PENDING` و `REMOTE_STATUS=PENDING` در Backup محلی ثبت شده بود؛ این گزارش آن را به SUCCESS تغییر نمی‌دهد.
8. آزمون موفق Restore به معنی تأیید کامل سامانه Backup، Retention، Retry، هشدارها یا مقاصد خارجی نیست.

## 12. اقدامات بعدی و کنترل‌های ایمنی

موارد زیر هنوز نیازمند مراحل جداگانه و تأیید مناسب هستند:

- تکمیل انتقال و تأیید مستقل Backup در ParsPack و Google Drive.
- اجرای Download و Restore آزمایشی از هر مقصد خارجی، به‌صورت مستقل.
- تکمیل Backup و Restore تصاویر و تطبیق checksum نمونه‌ها.
- آزمون شکست مقصد، Retry، هشدار و وضعیت PARTIAL.
- تکمیل کنترل‌های فضای دیسک، سقف صف، قفل هم‌زمانی و Retention.
- آزمون مستند بازیابی کلید از نسخه پشتیبان مستقل.
- به‌روزرسانی Risk Register بر اساس شواهد تکمیلی.
- تهیه گزارش نهایی Phase 10 پس از تکمیل تمام Gateها.

### حفظ آثار و عدم پاک‌سازی

تا زمان تأیید جداگانه:

- کلیدهای قدیمی حذف نشوند.
- کانتینر و Volumeهای آزمایشی حذف نشوند.
- فایل‌های Backup، کپی‌های انتقال، فایل‌های رمزگشایی‌شده و Rollbackها حذف نشوند.
- فایل‌های تنظیمات Rollback حفظ شوند.
- هیچ تغییری روی Production انجام نشود.
- سرویس MongoDB محلی ویندوز روی `127.0.0.1:27017` دست‌کاری نشود.

---

## 13. نتیجه نهایی

**Restore آزمایشی دیتابیس Staging در کانتینر ایزوله: PASS بر اساس معیارهای مشاهده‌شده.**

مبنای PASS:
- آرشیو رمزگشایی‌شده و GZIP سالم بود.
- انتقال فایل به کانتینر با SHA-256 برابر تأیید شد.
- مقصد قبل از Restore خالی بود.
- Restore با ۴ سند موفق و صفر خطای درج پایان یافت.
- Indexهای کلیدی، از جمله Unique و Text، در دیتابیس وجود داشتند.
- تمام ۱۱ Collection با اعتبارسنجی کامل MongoDB معتبر گزارش شدند.

**وضعیت کل سامانه Backup / Phase 10: هنوز تکمیل یا تأیید نهایی نشده است.** مقاصد خارجی، تصاویر، آزمون مستقل کلید پشتیبان، Retry/هشدار، Retention و سایر Gateهای طراحی باید جداگانه تکمیل شوند.
