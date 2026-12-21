# Discovery: ذخیره تصاویر Carpet روی VPS به‌جای ParsPack FTP

- تاریخ: 2026-12-22
- مبنا: `mohamadpersboy/storefront`، Branch `docker-migration`، Commit `677131f` (۱۱۵ Commit جلوتر از `main`، صفر عقب‌تر)
- نوع: فقط‌خواندنی. هیچ کد، تنظیم، VPS یا فایل رسانه‌ای تغییر نکرد.
- برچسب‌ها: **VERIFIED** = در کد دیده شد. **NOT VERIFIED** = ادعا یا کدی که اجرا نشد. **UNKNOWN** = اطلاعات موجود نیست. **پیشنهاد** = نظر این گزارش.
- تست، Build و دسترسی به VPS در این بررسی انجام نشد.

## ۱. خلاصه مدیریتی
- انتقال شدنی است. **پیشنهاد:** دیسک VPS، نوشتن توسط App، خواندن عمومی مستقیم توسط Nginx، Adapter کوچک.
- اگر دامنه `media.saghatchi.ir` و Keyها ثابت بمانند، دیتابیس تغییر نمی‌کند.
- ریسک اصلی: یک دیسک، بدون Backup از طرف Provider. Backup تصاویر هنوز اجرای واقعی ندارد. تا Restore موفق، Cutover نکنید.
- دو مشکل فعلی باید همراه کار رفع شوند: حذف فایل بدون بررسی مالکیت و ارجاع (F-01)، و دامنه Hardcode (F-02).

## ۲. معماری فعلی

`Browser → POST /api/v1/uploads → Auth → sharp → WebP → FTP (ParsPack)`
`Browser ← https://media.saghatchi.ir/<folder>/<uuid>.webp` (مستقیم یا از `/_next/image`)

- **Upload (VERIFIED):** مقصدها: product، bank، banner، category، brand، notification (هرکدام Permission جدا) و review-image (کاربر واردشده و واجد شرایط).
- **محدودیت‌ها:** فایل ۱۰MB، ۴۰ مگاپیکسل، حداکثر ضلع ۲۵۶۰، خروجی WebP q82. نام UUID سمت سرور. Rate Limit در حافظه: ادمین ۶۰ و نظر ۱۰ در ۱۰ دقیقه.
- **ورودی مجاز:** jpeg، png، webp، avif، gif، tiff بر اساس محتوای واقعی (metadata در sharp). خروجی همیشه دوباره Encode می‌شود.
- **Storage:** آپلود با نام موقت و بعد Rename. حداکثر ۴ اتصال. Timeout ۱۵ ثانیه.
- **Blur:** فقط category، brand، banner.
- **Delete:** Route حذف مستقیم وجود ندارد. پاک‌سازی بعد از تغییر DB انجام می‌شود و Best-effort است.
- **Orphan:** `scripts/ops/media-orphans.mjs`. پیش‌فرض Dry-run. با `--apply` حذف می‌کند.

### رفتار حذف (VERIFIED)
| موجودیت | رفتار |
|---|---|
| Product | ویرایش: تصاویر حذف‌شده پاک می‌شوند. حذف Soft: فایل می‌ماند. |
| Category | ویرایش و حذف (با فرزندان): پاک می‌شود. |
| Brand | ویرایش و حذف: پاک می‌شود. |
| Banner، Bank | هنگام تعویض پاک می‌شود (Route `[id]`). |
| Notification | تصویر اصلی و تصاویر داخل HTML. |
| Review | حذف Soft است، ولی فایل‌ها فوراً پاک می‌شوند. |
| Upload رهاشده (Save نشده) | Orphan می‌ماند. |

## ۳. شواهد فایل‌به‌فایل

| فایل | نقش / وابستگی |
|---|---|
| `src/lib/media/ftp-storage.ts` | `uploadMedia` (خط ۷۶)، `removeMedia` (۹۹)، `removeManyMedia` (۱۰۷)، `readMedia` (۱۲۷)، `mediaUrl` (۷۲)، `SAFE_MEDIA_ID` (۸) |
| `src/lib/media/cleanup.ts` | `mediaKeyFromUrl`، `mediaKeysInText`، `keysToRelease`، `releaseMedia` |
| `src/lib/media/upload-client.ts` | `uploadImage`؛ مستقل از نوع Storage |
| `src/lib/media/upload-limit.ts` | `takeUploadSlot` |
| `src/app/api/v1/uploads/route.ts` | `TARGETS`، `boundedRequest`، `POST` |
| `src/app/api/v1/{products,categories,brands,banners,banks}/[id]/route.ts`، `notifications/manage/[id]/route.ts` | فراخوان `releaseMedia` |
| `src/lib/reviews/images.ts` | `checkImageUrlShape`، `validateReviewImages` (فایل را می‌خواند)، `cleanupReviewImages` |
| `src/lib/reviews/service.ts` | پاک‌سازی هنگام حذف نظر (خط ۹۲) |
| `src/config/env.ts` | `FTP_HOST/PORT/USER/PASSWORD/SECURE/TLS_REJECT_UNAUTHORIZED/ROOT_DIR/PUBLIC_BASE_URL` |
| `src/lib/notifications/links.ts` (خط ۲۲)، `sanitize.ts` | دامنه رسانه Hardcode |
| `next.config.ts` (خط ۲۸) | `remotePatterns` Hardcode |
| `src/models/{Product,Review}.ts` | `images[].publicId` و `url` |
| `src/models/{Category,Brand,Banner,Bank}.ts` | URL و PublicId جدا |
| `src/models/{Notification,AboutUs}.ts` | فقط URL (و HTML در Notification) |
| Uploaderها در `src/components/` | product، category، brand، bank، banner، notification، review-picker |
| `Dockerfile`، `.env.production.example`، `scripts/staging/staging-setup.sh`، `.github/workflows/ci.yml`، `scripts/ci/*` | متغیرهای FTP (واقعی یا Dummy) |
| `scripts/backup/bk/images.py`، `broker/docker-broker.py` | Backup تصاویر |

`publicId` امروز همان Key نسبی است: `<folder>/<uuid>.webp`. برای نظر: `reviews-<userId>/<uuid>.webp`.

## ۴. Docker و VPS
- **Dockerfile (VERIFIED):** کاربر UID/GID 1001. npm حذف شده. `/app/.next` متعلق به 1001.
- **Production Compose:** `cap_drop: ALL` و `no-new-privileges`. Root FS برای App هنوز `read_only` نیست. فقط Volume کش تصاویر دارد. `app-cache-init` مالکیت Volume را تنظیم می‌کند.
- **Staging Compose:** App با `read_only` و tmpfs. Volume رسانه ندارد.
- **Nginx:** `nginx-unprivileged` (UID 101)، `read_only`، پروفایل `edge`. Location رسانه عمداً وجود ندارد.
- **Deploy:** `deploy.sh` فقط `up -d app` اجرا می‌کند. Mount جدید Nginx با آن اعمال نمی‌شود؛ `scripts/vps/edge.sh` لازم است.
- **Monitor:** دیسک `/` با آستانه ۸۵٪.
- **UNKNOWN:** مالکیت واقعی پوشه‌ها، فضای آزاد امروز، تعداد و حجم فایل‌های ParsPack، اینکه Staging امروز اجراست یا نه.
- طبق ثبت قبلی، دامنه `staging.saghatchi.ir` به Containerهای اصلی (`storefront-app`) وصل است، نه Stack مستقل Staging.

### Mount پیشنهادی
- Host: `/opt/storefront/media` با مالک `1001:1001`، پوشه `0755`، فایل `0644`.
- App: `/opt/storefront/media:/srv/media` (خواندن/نوشتن). با `read_only` سازگار است.
- Nginx: همان مسیر با `:ro`.
- Staging: `/opt/storefront-staging/media`. هیچ Mount مشترک.
- Bind mount بر Named volume ترجیح دارد: Backup و بازرسی ساده‌تر است. `down -v` آن را حذف نمی‌کند.
- پوشه را قبل از Compose بسازید (الگوی `app-cache-init` یا اسکریپت Setup).

### نمونه Nginx (پیشنهاد، تست‌نشده)
```nginx
server {
  listen 8443 ssl http2;
  server_name media.saghatchi.ir;
  # ssl_certificate ... ; include tls.conf
  root /srv/media;
  disable_symlinks on;
  location ~ ^/[a-z0-9-]+/[a-f0-9-]+\.webp$ {
    limit_except GET { deny all; }
    include /etc/nginx/snippets/security-headers.conf;
    add_header Cache-Control "public, max-age=31536000, immutable";
    try_files $uri =404;
  }
  location / { return 404; }
}
```
`root` استفاده شود، نه `alias`. فایل موقت آپلود با Regex بالا منطبق نمی‌شود. سرور پورت 80 برای ACME هم لازم است.

## ۵. مقایسه گزینه‌ها
| معیار | دیسک + تحویل با Nginx | دیسک + تحویل با Next/API | ParsPack FTP (فعلی) | S3-compatible (آینده) |
|---|---|---|---|---|
| امنیت | خوب؛ بدون رمز FTP | وابسته به کد Route | رمز در App؛ TLS پیش‌فرض خاموش | خوب با Key محدود |
| کارایی | بهترین روی یک سرور | بار روی Node | وابسته به شبکه؛ Upload کندتر | خوب |
| پایداری | یک دیسک | یک دیسک | جدا از VPS | معمولاً بالاتر |
| عملیات | متوسط | کم‌تا‌متوسط | موجود | متوسط |
| هزینه | بدون هزینه جدید | بدون هزینه جدید | هزینه Host (UNKNOWN) | UNKNOWN |
| Backup/Restore | لازم و حیاتی | لازم و حیاتی | لازم | لازم |
| مقیاس | محدود به دیسک و یک نود | ضعیف‌تر | سقف ۱۰GB (ثبت قبلی) | بهترین |
| کار انتقال | متوسط | متوسط | صفر | متوسط تا زیاد |

«پوشه اختصاصی Host + Nginx» همان گزینه اول است. تحویل با API فقط برای فایل خصوصی لازم است. تصاویر فعلی عمومی‌اند.

## ۶. معماری هدف (پیشنهاد)
Adapter ارزش دارد: سه مصرف‌کننده (Upload، Cleanup، Review) و دو مقصد واقعی (FTP برای Rollback، Local). بیشتر از این Abstraction لازم نیست.

| متد | قرارداد |
|---|---|
| `put(folder, bytes)` | Key سمت سرور. Temp در همان پوشه، fsync، rename. خروجی `{publicId, url}`. |
| `read(publicId, maxBytes)` | `Buffer` یا `null` اگر نیست/بزرگ است. خطای زیرساخت باید از «نیست» جدا شود. |
| `remove(publicId)` | نبودن فایل = موفق. |
| `removeMany(ids)` | فهرست ناموفق‌ها. |
| `url(publicId)` | Base + Key. بدون I/O. |
| `stat(publicId)` | اندازه و mtime. |
| `list()` | فقط برای Orphan و Manifest. |

- Env: `MEDIA_DRIVER=ftp|local`، `MEDIA_LOCAL_DIR`، `MEDIA_PUBLIC_BASE_URL` (نام قدیمی `FTP_PUBLIC_BASE_URL` مدتی پذیرفته شود). متغیرهای FTP فقط در حالت `ftp` اجباری باشند.
- `publicId` و URL ثابت بمانند.
- Driver محلی: Key را با `SAFE_MEDIA_ID` بررسی کند، مسیر Resolve‌شده داخل Root باشد، Symlink رد شود.
- Vercel دیسک پایدار ندارد. `local` فقط برای Docker است؛ پیش‌فرض `ftp` بماند.
- S3 بعداً Driver سوم با همان Key است.

## ۷. سازگاری داده و مهاجرت
- **VERIFIED:** URL کامل در DB ذخیره می‌شود. HTML اعلان‌ها هم URL دارد.
- URL قدیمی و جدید روی دو دامنه می‌توانند نمایش داده شوند، اگر هر دو Allow شوند. ولی Cleanup و اعتبارسنجی نظر فقط یک Base را می‌شناسند.
- **تغییر دامنه پیشنهاد نمی‌شود:** بازنویسی DB، HTML، `next.config` و Sanitizer لازم می‌شود. Sanitizer تصویر دامنه دیگر را هنگام ذخیره حذف می‌کند.
- **همان دامنه:** بدون تغییر DB. DNS زیردامنه باید به VPS برود.
- طبق ثبت قبلی، داده Atlas آزمایشی بود و DB روی VPS خالی شروع شد. وضعیت امروز UNKNOWN است. اگر هنوز فقط داده آزمایشی است، مهاجرت بسیار ساده‌تر است.

### ترتیب Cutover
1. Backup/Restore تأیید شود.
2. TTL رکورد `media` کم شود.
3. Certificate دامنه `media` قبل از تغییر DNS آماده شود (مثلاً DNS-01).
4. Nginx رسانه نصب و با `curl --resolve` تست شود.
5. Upload متوقف شود. فایل‌ها از ParsPack به VPS کپی شوند. تعداد، اندازه و SHA-256 مقایسه شود.
6. DNS تغییر کند و `MEDIA_DRIVER=local` فعال شود.
7. Upload تا پایان TTL متوقف بماند یا Sync تکرار شود.
8. ParsPack حداقل ۱۴ روز دست‌نخورده بماند.

### Rollback
- اول فایل‌های ساخته‌شده بعد از Cutover از VPS به FTP برگردند. برای این اسکریپت لازم است.
- بعد DNS و `MEDIA_DRIVER=ftp` برگردند.
- Image قدیمی همیشه روی FTP می‌نویسد. اگر DNS روی VPS بماند، آپلودهایش 404 می‌شوند. **Rollback خودکار `deploy.sh` هم همین خطر را دارد.** راه: Rollback فقط به Imageهای دارای Adapter، یا DNS هم‌زمان برگردد.
- Cleanup در دوره گذار فقط از یک مقصد حذف می‌کند. مقصد دیگر Orphan می‌گیرد؛ این امن‌تر از حذف دوطرفه است.

## ۸. امنیت و ریسک‌ها

### یافته‌ها
| کد | شدت | وضعیت | شرح |
|---|---|---|---|
| F-01 | مهم | VERIFIED (کد؛ بازتولید نشده) | برای product/category/brand/banner/bank، `publicId` از Client پذیرفته می‌شود و با URL و پوشه تطبیق داده نمی‌شود. `releaseMedia` ارجاع دیگران را بررسی نمی‌کند. کاربر دارای مجوز یک بخش، یا خطای داده، می‌تواند فایل بخش دیگر را حذف کند. |
| F-02 | مهم | VERIFIED | `media.saghatchi.ir` در `next.config.ts` و `links.ts` ثابت است. |
| F-03 | متوسط | VERIFIED | نظر حذف Soft می‌شود ولی تصویرش فوراً پاک می‌شود. |
| F-04 | متوسط | VERIFIED | `maximumDiskCacheSize` برای کش تصاویر تنظیم نشده است. |
| F-05 | متوسط | VERIFIED | Staging از همان حساب FTP اصلی استفاده می‌کند (فقط Root متفاوت). |
| F-06 | متوسط | VERIFIED | `docs/PHASE10-IMAGES-BACKUP.md` می‌گوید پیاده‌سازی نشده؛ کد و تست وجود دارد. |
| F-07 | کم | VERIFIED | `readMedia` خطای دانلود را `null` می‌کند؛ قطعی Storage شبیه «تصویر نامعتبر» دیده می‌شود. |
| F-08 | کم | VERIFIED | پردازش هم‌زمان `sharp` سقف سراسری ندارد. |

**رفع F-01 (پیشنهاد):** بررسی `url === url(publicId)` و پوشه مجاز هر موجودیت؛ قبل از حذف، بررسی ارجاع در همه Collectionها.

### موارد دیگر
- **Traversal:** Regex فعلی `..` و `/` اضافی را رد می‌کند. برای Local، کنترل Symlink هم اضافه شود.
- **محتوا:** Re-encode به WebP خوب است. `nosniff` برای رسانه حفظ شود.
- **دسترسی:** خواندن عمومی؛ نوشتن فقط App. Nginx فقط `ro`.
- **تصاویر نظر و شناسه:** پوشه `reviews-<userId>` شناسه داخلی کاربر را در URL نشان می‌دهد (رفتار فعلی). Autoindex خاموش بماند.
- **دیسک:** سقف کل رسانه، هشدار ۷۰/۸۵٪، رد Upload وقتی فضای آزاد کم است. رسانه روی همان دیسک MongoDB است؛ پر شدن آن DB را هم متوقف می‌کند.
- **Rate Limit:** برای Location رسانه، محدودیت ملایم اضافه شود (IP مشترک موبایل).
- **Cache:** نام UUID تغییرناپذیر است. بعد از حذف، مرورگر و `/_next/image` ممکن است نسخه Cache را نشان دهند (TTL پیش‌فرض Next 16.4.6: ۴ ساعت).
- **Next Optimizer (NOT VERIFIED):** Container باید دامنه عمومی همان سرور را صدا بزند (Hairpin). Next آدرس خصوصی را رد می‌کند. پس با `extra_hosts` به IP داخلی اشاره ندهید.
- **دسترس‌پذیری:** پهنای باند و DDoS تصاویر از این پس روی VPS است.

## ۹. Backup و Recovery (وضعیت فاز ۱۰)

**VERIFIED در کد (`bk/images.py`):**
- Manifest از همه Collectionها (فقط فایل‌های ارجاع‌شده).
- دانلود HTTPS، بدون Redirect، با سقف اندازه؛ SHA-256.
- آرشیو Google Drive به‌صورت Content-addressed و Append-only؛ Verify بعد از Upload.
- Retry با Backoff، Tombstone، Alert.
- Retention فقط Dry-run است. شیء خودکار حذف نمی‌شود.
- اسکریپت Manifest با Template مجاز Broker منطبق است. این با فراخوانی تابع خالص `stdin_ok` بررسی شد، نه با اجرای Backup.

**NOT VERIFIED:** اجرای واقعی، فعال بودن `BACKUP_IMAGES_ENABLED`، Restore. `scripts/backup/test/test_images.py` ده تست دارد؛ در این بررسی اجرا نشد.

**شکاف‌ها:**
- مستند و `INFRASTRUCTURE-OPEN-ITEMS.md` (R-06 OPEN) با کد هماهنگ نیستند.
- Restore کامل تصاویر به یک پوشه وجود ندارد. فقط `sample_verify` تعدادی Object تصادفی را Hash می‌کند.
- فایلی که یک‌بار آرشیو شده، دوباره از منبع بررسی نمی‌شود. خرابی منبع دیده نمی‌شود.
- حساب روی VPS می‌تواند به Drive دسترسی داشته باشد. Append-only در کد است، نه تضمین سمت Drive. نسخه مقصد در برابر Ransomware روی VPS محافظت کامل ندارد.

**پیشنهاد:**
- Restore کامل: Manifest → پوشه ایزوله با همان Keyها → مقایسه تعداد، اندازه، SHA-256 همه فایل‌ها → نمایش نمونه با Nginx آزمایشی.
- نمونه‌گیری هفتگی و Restore کامل ماهانه.
- نسخه دوم خارج از VPS (مثلاً ParsPack به‌عنوان Mirror فقط‌افزودنی) یا Pull از ماشین دیگر.
- Job هفتگی Re-hash فایل‌های محلی با Manifest.
- بعد از انتقال، `IMAGE_SOURCE_BASE_URL` می‌تواند ثابت بماند. خواندن مستقیم از دیسک بعداً بهینه‌سازی است.

## ۱۰. ماتریس تست
| گروه | سناریو | انتظار |
|---|---|---|
| Upload/Read | هر ۷ مقصد | 200، فایل WebP، URL عمومی |
| Auth | مهمان، بدون مجوز، محصول غیرمجاز | 401/403 |
| Validation | متن با پسوند jpg، SVG، >10MB، >40MP، نسبت نظر غلط | 4xx، بدون فایل |
| Security | `../`، URL کدشده، Symlink، PUT/DELETE، autoindex | رد/404 |
| F-01 | `publicId` متعلق به بخش دیگر | رد؛ فایل باقی |
| Concurrency | ۲۰ Upload هم‌زمان | بدون فایل ناقص؛ حافظه محدود |
| Failure | دیسک پر، پوشه بدون مجوز، فایل گمشده | 503/404 روشن؛ رکورد سالم |
| Cleanup | تعویض، حذف، ارجاع مشترک | فقط فایل بی‌ارجاع حذف شود |
| Orphan | Dry-run، سن کم، ارجاع داخل HTML | گزارش درست |
| Persistence | Restart، Redeploy، Rollback Image | فایل‌ها باقی |
| Optimizer | `/_next/image` از دامنه رسانه | 200 |
| Backup/Restore | کامل، فایل خراب، مقصد قطع | Hash برابر؛ Alert |
| Isolation | Staging آپلود/حذف | Production دست‌نخورده |
| Rollback | برگشت به FTP + Sync معکوس | بدون 404 |

تست‌های موجود در `src/lib/media/__tests__/` و Route Upload باید حفظ و برای Driver محلی تکرار شوند (Contract test).

## ۱۱. فازهای پیاده‌سازی
| فاز | کار | وابستگی | دروازه |
|---|---|---|---|
| M0 | پاسخ سؤال‌ها؛ شمارش فایل و دیسک | — | تصمیم ثبت‌شده |
| M1 | رفع F-01 و F-02 روی FTP | M0 | تست سبز |
| M2 | Adapter + Driver محلی + Contract test | M1 | Lint/Typecheck/Test/Build |
| M3 | Compose، Nginx، Staging ایزوله | M2 | ماتریس Upload/Security/Persistence |
| M4 | Backup محلی، Restore کامل، هشدار دیسک | M2 | Restore با ۱۰۰٪ Hash برابر |
| M5 | تمرین کپی و Rollback روی Staging | M3، M4 | تمرین موفق |
| M6 | Cutover با تأیید مالک | M5، Cert، DNS | Smoke test |
| M7 | مراقبت ۱۴ روز؛ بعد تصمیم درباره FTP | M6 | تأیید مالک |

برآورد زمان تقویمی داده نشده است. M7 حداقل ۱۴ روز است.

## ۱۲. سؤال‌ها و Blockerها
**Blocker قبل از Cutover:**
1. Restore واقعی تصاویر انجام نشده است.
2. DNS و Certificate برای `media.saghatchi.ir` برنامه می‌خواهد.
3. ظرفیت امروز دیسک و حجم فایل‌ها UNKNOWN است.

**سؤال‌ها (با پیش‌فرض):**
1. دامنه `media.saghatchi.ir` ثابت بماند؟ پیش‌فرض: بله.
2. هنوز همه تصاویر آزمایشی‌اند؟ پیش‌فرض: تا تأیید شما، خیر فرض می‌شود و کپی کامل انجام می‌شود.
3. ParsPack بعد از انتقال نقش Mirror داشته باشد؟ پیش‌فرض: بله، تا Restore ثابت شود.
4. سقف حجم رسانه؟ پیش‌فرض: ۲۰GB با هشدار ۷۰٪.
5. قطعی کوتاه Upload هنگام Cutover پذیرفتنی است؟ پیش‌فرض: بله.

**نکته:** این تصمیم، فاز ۷ مسترپرامپت (تصاویر روی ParsPack) را تغییر می‌دهد. بعد از تأیید، `CLAUDE.md` و مستندها باید به‌روز شوند.
