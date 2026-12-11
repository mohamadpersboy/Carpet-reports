# Phase 9.5 — F1/F3 Compatibility Discovery (فقط خواندنی)

تاریخ: ۱۱ دسامبر ۲۰۲۶ | Repository: `mohamadpersboy/storefront`، شاخه `docker-migration`، HEAD بررسی‌شده `fb3f354`.
در این Phase هیچ فایلی در Repository برنامه تغییر نکرد، هیچ دستوری روی VPS اجرا نشد و `main` دست‌نخورده است.

**برچسب‌ها:** `VERIFIED` (از Source Code نسخه 16.4.6 یا فایل Repository یا شواهد VPS که مالک آورده) · `INFERRED` (استنباط از شواهد) · `NOT VERIFIED` (شاهد نداریم) · `NOT TESTED` (آزمون اجرا نشده).

---

## ۱. Executive Summary

1. **F1 به‌شکل فعلی (`isrFlushToDisk=false`) و F3 با هم قابل جمع نیستند.** در Next 16.4.6 کش دیسکی تصاویر فقط وقتی فعال می‌شود که `isrFlushToDisk=true` باشد. با `false`، Volume پایدار F3 هرگز استفاده نمی‌شود. `VERIFIED` (`image-optimizer.js:348`).
2. **اما `read_only: true` و `isrFlushToDisk=true` با هم ممکن است** اگر فقط دو مسیر قابل‌نوشتن اضافه شود: Volume برای `/app/.next/cache/images` (همین F3) و یک `tmpfs` برای `/app/.next/server/route-cache`. این ترکیب (سناریو B) هر دو هدف را نگه می‌دارد. **فقط از کد استنباط شده؛ `NOT TESTED`.**
3. **پیشنهاد:** سناریو B به‌عنوان معماری هدف، با یک تست Staging قبل از هر تغییر Production. تا آن زمان Production روی وضعیت فعلی (سناریو C: `read_only` خاموش، F3 اجراشده) می‌ماند.
4. `isrFlushToDisk` را **تغییر ندهید** (پیش‌فرض `true` بماند). `read_only` را **هنوز** برای Production روشن نکنید. سقف Cache برابر 1 GiB پیشنهاد می‌شود (بخش ۷).
5. **هشدار مهم:** Image Staging فعلی F1 (`isrFlushToDisk=false`) با Production متفاوت است؛ رفتار Image و ISR در آن، نماینده Production نیست.

---

## ۲. وضعیت فعلی F1 و F3

| مورد | وضعیت | برچسب |
|---|---|---|
| F1 | PARTIAL: Staging با `read_only` + `isrFlushToDisk=false` + Mongo مستقل برای صفحه اصلی سالم گزارش شده؛ چند تست از برنامه ده‌گانه اجرا نشده (تصویر، آپلود، `EROFS` در لاگ، `docker diff` کامل) | VERIFIED (گزارش F1 Final Combined) |
| Production app: `read_only` | ندارد. در `docker-compose.prod.yml` فقط `cap_drop: [ALL]` و `no-new-privileges` هست | VERIFIED (فایل) |
| Production Image: `isrFlushToDisk` | `true` (Build بدون `ISR_FLUSH_TO_DISK`، `required-server-files.json` در Build محلی `true` بود) | VERIFIED (گزارش F1 + `config-shared.js:233`) |
| Staging Image F1 | `isrFlushToDisk=false` (Tag `staging-isr0-…`) | VERIFIED (گزارش F1) |
| F3 | کد و تست‌ها Push شده؛ تست ایزوله روی VPS: PASS=16 FAIL=0 | VERIFIED (گزارش F3 و خروجی مالک) |
| F3 در `docker compose up -d app` واقعی و Rollback واقعی | اجرا نشده | NOT TESTED |
| `main` در برابر `docker-migration` | `main` صفر Commit جلوتر و ۷۱ Commit عقب‌تر است (`git rev-list --left-right --count`) | VERIFIED |

---

## ۳. شواهد Source Code و مسیرهای واقعی Cache (Next 16.4.6)

مسیرها از `node_modules/next/dist/` نسخه نصب‌شده خوانده شد. شماره خط‌ها تقریبی‌اند.

| داده | مسیر در کانتینر | نوشتن توسط | شرط | برچسب |
|---|---|---|---|---|
| کش تصاویر بهینه‌شده | `/app/.next/cache/images/<key>/…` | `image-optimizer.js` (`writeToCacheDir`) | `isrFlushToDisk=true` و `maximumDiskCacheSize≠0` و بدون Custom Handler (خط ۳۴۸) | VERIFIED |
| ISR (کلیدهای محدوده‌دار `/route-cache/...`) | `/app/.next/server/route-cache/<kind>/<sha256>/…` (`ROUTE_CACHE_DIRECTORY='route-cache'`، `serverDistDir`) | `FileSystemCache.set` / `promoteSeed` | `flushToDisk=true` | VERIFIED (کد) + شاهد Runtime مالک: `docker diff` حدود ۷۴۰ KB فقط در `route-cache` |
| ISR (کلیدهای عادی) | `/app/.next/server/app/*` و `/server/pages/*` | `FileSystemCache.set` | `flushToDisk=true` | VERIFIED (کد). در Runtime دیده نشد |
| Data Cache برای `fetch` | `/app/.next/cache/fetch-cache/` | `FileSystemCache.set` | `flushToDisk=true` و `fetch` کش‌شونده | VERIFIED (کد). برنامه `fetch` کش‌شونده ندارد (INFERRED از F1 Discovery) |
| فایل‌های Build (`page.js`، Seed) | `/app/.next/server/app` (حدود ۲۰ MB) | فقط Build | — | VERIFIED (گزارش F1) |
| `/tmp` (sharp/libvips) | `/tmp` | نامشخص | — | NOT VERIFIED |

**اشکال‌های Source Code (VERIFIED):**
- `FileSystemCache.set()` اول حافظه را پر می‌کند و بعد، فقط اگر `flushToDisk` باشد، روی دیسک می‌نویسد (`if (!this.flushToDisk || !data) return;`).
- `incremental-cache/index.js` (خط ~۵۵۰): خطای نوشتن Cache در `try/catch` است و فقط `console.warn('Failed to update prerender cache for', …)` می‌زند. ISR با نوشتن ناموفق از کار نمی‌افتد.
- `promoteSeed` با `flushToDisk=false` برمی‌گردد؛ خطایش هم فقط در حالت Debug لاگ می‌شود.
- کلید ISR و کلید تصویر **Build ID** ندارند (کلید ISR از `sha256(sourceRoute)`). پس Volume پایدار برای ISR ممکن است محتوای Build قدیمی را بعد از Deploy نگه دارد. این **INFERRED** است و تست نشده.
- `cacheMaxMemorySize` پیش‌فرض 50 MB است (`config-shared.js:102`). VERIFIED.
- `ResponseCache` تصاویر فقط حافظه‌ای است، با TTL ده ثانیه و حداکثر ۱۵۰ ورودی (`response-cache/index.js:50,54`). VERIFIED.

---

## ۴. رفتار `isrFlushToDisk`

| پرسش | `true` (پیش‌فرض Production) | `false` (Staging F1) |
|---|---|---|
| ISR در حافظه | بله (حداکثر 50 MB) | بله (حداکثر 50 MB) |
| ISR روی دیسک | بله: `server/route-cache` (و `server/app` برای کلیدهای عادی) | **خیر** |
| خواندن Seed ساخته‌شده در Build (`server/app/*.html`) | بله | بله (خواندن از دیسک همچنان انجام می‌شود، فقط‌خواندنی) |
| ارتقای Seed به `route-cache` | بله | خیر |
| محتوای تازه‌شده بعد از Restart | از `route-cache` بازیابی می‌شود (اگر Volume/لایه نوشتنی بماند) | **از دست می‌رود؛ برمی‌گردد به Seed زمان Build** (با شاهد Staging: بعد از Restart اولین پاسخ `STALE`) |
| تخلیه LRU حافظه (بیش از 50 MB) | محتوا از دیسک برمی‌گردد | محتوای تازه‌شده گم می‌شود |
| کش دیسکی تصاویر | **فعال** | **غیرفعال** (کش فقط ۱۰ ثانیه/۱۵۰ ورودی در حافظه) |
| `read_only: true` بدون مسیر نوشتنی | هر Revalidate هشدار `Failed to update prerender cache` می‌دهد؛ ISR در حافظه کار می‌کند (INFERRED) | بدون نوشتن؛ سازگار (VERIFIED با Staging) |

- **VERIFIED:** `read_only` به‌تنهایی با `isrFlushToDisk=true` **خطای کشنده نمی‌دهد**، اما نوشتن ISR ناموفق می‌شود و هشدار می‌دهد. پاسخ سؤال ۴ و ۵: بله قابل استفاده است، ولی برای ISR پایدار **باید** مسیر نوشتنی `server/route-cache` داشت.
- **تأثیر روی بازیابی و Restart:** با `false`، Restart یعنی بازگشت به Seed. با `true` + `tmpfs`، Restart هم همین است (tmpfs پاک می‌شود)، ولی در طول عمر کانتینر LRU حافظه خطر از دست رفتن محتوا ندارد. با `true` + لایه نوشتنی (وضعیت فعلی) ISR از Restart ساده می‌گذرد و فقط با Recreate (Deploy) پاک می‌شود (INFERRED).
- **تفاوت با نسخه‌های قبلی:** در Next 15.5.0 (تاربال بررسی شد) نوشتن کش تصویر هم به `isrFlushToDisk` وابسته است (`image-optimizer.js:665`)، ولی `maximumDiskCacheSize` و `route-cache` وجود ندارند. `VERIFIED` فقط برای 15.5.0؛ نسخه‌های دیگر بررسی نشد.

---

## ۵. تحلیل Volume و Init Service (F3)

| پرسش | پاسخ | برچسب |
|---|---|---|
| Mount دقیق | `next_image_cache:/app/.next/cache/images` (Volume نام‌دار `storefront_next_image_cache`)، فقط همین یک Mount روی `app` | VERIFIED (فایل + تست) |
| فقط Image Cache قابل نوشتن است؟ | نه. `read_only` برای Production روشن نیست؛ کل لایه کانتینر نوشتنی است. فقط **Mount** پایدار منحصر به تصاویر است | VERIFIED |
| `app-cache-init` در Deploy | `deploy.sh` فقط `up -d app` اجرا می‌کند؛ `depends_on: service_completed_successfully` Init را جلوتر اجرا می‌کند | INFERRED (رفتار Compose). `NOT TESTED` با Compose واقعی |
| Rollback | `up -d app` با `IMAGE_TAG` قبلی؛ Init هم با همان Tag دوباره ساخته می‌شود (Image قبلی باید `chown` داشته باشد) | INFERRED / NOT TESTED |
| کفایت `service_completed_successfully` | برای ترتیب کافی است. اگر Init شکست بخورد، `up` برای هر دو (Deploy و Rollback) شکست می‌خورد (نقطه شکست مشترک) | INFERRED |
| مالکیت و اجرای مجدد Init | `chown 1001:1001 /cache` غیربازگشتی و Idempotent؛ در تست ایزوله روی VPS دو بار اجرا شد | VERIFIED (تست ایزوله) |
| Volume در Recreate | باقی می‌ماند و Cache HIT می‌ماند | VERIFIED (تست ایزوله روی VPS) |
| Volume در Deploy/Rollback | باقی می‌ماند چون هیچ اسکریپتی `down -v`/`volume rm`/`prune` ندارد؛ `docker volume prune` دستی روی Volume بدون کانتینر آن را پاک می‌کند | VERIFIED (تست استاتیک) / ریسک عملیاتی |
| سازگاری `read_only: true` | Volume و `tmpfs` با `read_only` سازگارند (Mount جدا از rootfs). با App واقعی `read_only` **اجرا نشده** | INFERRED / NOT TESTED |
| Init تحت `read_only` | Init خودش `read_only: true` است و در تست موفق بود | VERIFIED |
| Dockerfile | `mkdir -p /app/.next/cache && chown -R nextjs:nodejs /app/.next`؛ پوشه `images` در Image نیست، پس Volume جدید `root:root` می‌شود و Init لازم است | VERIFIED |
| `maximumDiskCacheSize` قابل‌تنظیم است؟ | بله. Schema: عدد صحیح ≥ 0 (`config-schema.js:741`)، نوع TypeScript موجود است. در `next.config.ts` فعلی تنظیم نشده | VERIFIED |

---

## ۶. مقایسه سناریوها

مفروض: Production Image با `isrFlushToDisk=true` جز در سناریو A.

| معیار | **A** `read_only` + `flush=false` + Volume تصاویر | **B** `read_only` + `flush=true` + Volume تصاویر + `tmpfs` برای `route-cache` (و `/tmp`) | **C** `read_only: false` + `flush=true` + Volume تصاویر (وضعیت فعلی) | **D** (پیشنهاد جایگزین) A + کش Nginx برای `/_next/image` |
|---|---|---|---|---|
| ISR | فقط حافظه (50 MB)، محتوا با Restart/تخلیه گم می‌شود | حافظه + `tmpfs` (حداکثر محدود به اندازه tmpfs)؛ با Restart برمی‌گردد به Seed | حافظه + لایه نوشتنی؛ از Restart ساده می‌گذرد، با Recreate پاک می‌شود | مانند A |
| Image Optimizer | **بدون کش دیسکی.** Volume F3 بی‌اثر (VERIFIED). هر درخواست بعد از ۱۰ ثانیه دوباره بهینه می‌شود (INFERRED) | کش دیسکی فعال روی Volume پایدار | کش دیسکی فعال روی Volume پایدار (VERIFIED با تست ایزوله) | کش در Nginx؛ App بدون کش دیسکی |
| Persistence بعد از Restart | تصاویر: خیر (جز Nginx در D). ISR: خیر | تصاویر: بله. ISR: خیر (عمداً) | تصاویر: بله. ISR: بله تا Recreate | تصاویر: بله (Nginx). ISR: خیر |
| امنیت Filesystem | بهترین (rootfs فقط‌خواندنی، بدون Volume نوشتنی غیرضروری) | خوب: rootfs فقط‌خواندنی؛ فقط ۲–۳ مسیر داده (`noexec,nosuid` برای tmpfs) | ضعیف‌تر: کل rootfs نوشتنی؛ `cap_drop ALL` و `no-new-privileges` فعلاً تنها لایه‌ها | بهترین برای App؛ پیچیدگی به Nginx می‌رود |
| مسیرهای نوشتنی لازم | `/tmp` (احتمالی) | `images` (Volume)، `server/route-cache` (tmpfs)، `/tmp` (tmpfs، NOT VERIFIED لازم بودن) | همه | `/tmp` (احتمالی)؛ Nginx: `proxy_cache_path` جدید |
| ریسک Deploy/Rollback | کم | متوسط: Mount `tmpfs` روی مسیر ناموجود و Init؛ NOT TESTED | کم (آزموده‌شده در تست ایزوله؛ Compose واقعی NOT TESTED) | متوسط: کلید Cache باید `Accept` را لحاظ کند، NOT TESTED |
| پیچیدگی عملیاتی | کم | متوسط | کم | متوسط–زیاد |
| تضعیف F1 | خیر | خیر | **بله** (F1 اجرا نمی‌شود) | خیر |
| برآورده‌شدن هدف F3 | **خیر** | بله (پس از تست) | بله | بله (به‌صورت متفاوت) |

نکته: Volume پایدار برای `route-cache` **رد می‌شود** (INFERRED): کلید ISR Build ID ندارد و محتوای قدیمی بعد از Deploy می‌تواند بماند.
نکته: سناریو A نمی‌تواند «F3 با Volume» را بدهد؛ فقط D می‌تواند پایداری تصاویر را بیرون از App بدهد.

---

## ۷. سقف Cache (`maximumDiskCacheSize`)

| پرسش | پاسخ | برچسب |
|---|---|---|
| پیش‌فرض | تعریف‌نشده؛ در زمان اولین استفاده `floor(bavail × bsize / 2)` از `statfs` همان مسیر (یعنی نیمی از فضای آزاد دیسک میزبان). با Snapshot دیسک F2 (72 GiB آزاد) حدود **36 GiB** | VERIFIED (کد `disk-lru-cache.external.js`) / عدد INFERRED |
| پشتیبانی 16.4.6 | بله. `z.number().int().min(0)`؛ مقدار `0` یعنی کش دیسکی تصاویر خاموش | VERIFIED |
| دامنه اثر | فقط Image Cache (LRU روی `cache/images`). ISR، `fetch-cache` و Seed را تحت تأثیر نمی‌گذارد | VERIFIED (تنها مصرف‌کننده `getOrInitDiskLRU` است) |
| هنگام رسیدن به سقف | LRU قدیمی‌ترین ورودی‌ها را حذف می‌کند (`rm` پوشه ورودی). ورودی منفرد بزرگ‌تر از سقف ثبت نمی‌شود و نوشته نمی‌شود، اما پاسخ همچنان ارسال می‌شود | VERIFIED (کد) |
| پایداری سقف بین Restart | LRU در شروع، ورودی‌های موجود دیسک را می‌خواند؛ سقف بعد از Restart هم اعمال می‌شود | VERIFIED (کد: `initCacheEntries`) |
| اندازه فعلی `/app/.next/cache/images` | نامعلوم | NOT VERIFIED |
| آیا 1 GiB مناسب است؟ | معقول و محافظه‌کارانه برای شروع: دیسک 89 GiB، پیش‌فرض بی‌نهایت‌گونه است. اندازه واقعی هنوز اندازه‌گیری نشده؛ با `du -sh` فقط‌خواندنی روی Production قابل‌اندازه‌گیری است | INFERRED |

**پیشنهاد (اعمال نشد):** `images.maximumDiskCacheSize: 1073741824` در `next.config.ts` (1 GiB). مقدار بایت صحیح است.

---

## ۸. ریسک‌ها و محدودیت‌ها

1. **Staging ≠ Production:** Image Staging F1 با `flush=false` ساخته شده؛ کش تصاویر و ISR آن با Production فرق دارد. نتیجه Staging F1 برای رفتار Production معتبر نیست مگر با `flush=true`.
2. شاهد «Staging: MISS→HIT برای PNG/JPG» که در درخواست F3 آمده، اگر Image `flush=false` بوده، می‌تواند فقط از کش حافظه‌ای ۱۰ ثانیه‌ای باشد و پایداری دیسکی را اثبات نمی‌کند. Image آن اجرا مشخص نیست: **NOT VERIFIED**.
3. **`tmpfs` از حافظه می‌خورد** و Production `mem_limit` ندارد (F2: VERIFIED). باید سقف `size=` صریح بگذاریم.
4. **`/tmp` و sharp/libvips:** NOT VERIFIED که برای تصاویر بزرگ فایل موقت لازم است.
5. **`docker volume prune` دستی** پاک‌کردن Cache را ممکن می‌کند (فقط Cache، بازسازی‌پذیر).
6. شکست `app-cache-init` هم Deploy و هم Rollback را می‌شکند؛ نقطه شکست مشترک.
7. `main` در برابر `docker-migration` فاصله ۷۱ Commit دارد؛ ادغام به `main` فقط با دستور شما.
8. تست F3 روی VPS ایزوله و بدون MongoDB و ParsPack واقعی بود.

---

## ۹. پیشنهاد نهایی معماری

**معماری هدف: سناریو B**، پس از تست Staging.

- Image Production بدون تغییر `isrFlushToDisk` (پیش‌فرض `true`).
- `read_only: true` برای `app`، با سه Mount:
  1. Volume `storefront_next_image_cache` روی `/app/.next/cache/images` (همان F3، با `app-cache-init`)
  2. `tmpfs` روی `/app/.next/server/route-cache` با `uid=1001,gid=1001,noexec,nosuid` و `size` محدود (مثلاً 32m؛ مشاهده‌شده حدود 740 KB)
  3. `tmpfs` روی `/tmp` (اگر Staging نشان داد لازم است؛ مشابه Staging فعلی)
- `images.maximumDiskCacheSize = 1073741824` (پس از تأیید شما).
- Staging F1 باید از Image با `flush=true` ساخته شود تا نماینده Production باشد؛ Build Arg `ISR_FLUSH_TO_DISK=0` فقط یک آزمون تاریخی می‌ماند.

**تا تأیید و موفقیت تست B:** Production در وضعیت C می‌ماند. جایگزین D فقط اگر B شکست بخورد.

**تست Staging پیشنهادی برای B (اجرا نشده؛ توسط مالک روی Staging):**
1. Image Production واقعی (`flush=true`) روی Staging با `read_only`، سه Mount بالا و Mongo مستقل Staging.
2. `docker diff` بعد از ترافیک: فقط مسیرهای Mount شده تغییر کنند؛ لاگ بدون `EROFS` و `Failed to update prerender cache`.
3. ISR: Revalidate صفحه اصلی و بررسی **بدنه** (نه فقط هدر)؛ قطع/وصل Mongo.
4. Image Optimizer: MISS→HIT؛ Recreate کانتینر → HIT؛ آپلود/خواندن تصویر بزرگ (نزدیک سقف 40 مگاپیکسل) و بررسی `/tmp`.
5. `docker compose up -d app` واقعی (ترتیب Init) و Rollback به Tag قبلی با Volume موجود.

---

## ۱۰. تصمیم‌های لازم از مالک

| # | تصمیم | پیشنهاد پیش‌فرض |
|---|---|---|
| ۱ | معماری هدف: B، C یا D | **B** (C تا آن زمان) |
| ۲ | تأیید اجرای تست Staging بخش ۹ | بله |
| ۳ | تغییر `isrFlushToDisk` | **نه** (پیش‌فرض `true` بماند) |
| ۴ | روشن‌شدن `read_only` برای Production | بعد از موفقیت تست B |
| ۵ | `maximumDiskCacheSize` و مقدار | **1 GiB**، بعد از اندازه‌گیری `du -sh` فقط‌خواندنی |
| ۶ | پذیرش اینکه ISR تازه‌شده با Restart به Seed برمی‌گردد (tmpfs) | بله |
| ۷ | بازتعریف Staging با `flush=true` و بستن F1 پس از B | بله |

---

## ۱۱. موارد NOT VERIFIED / NOT TESTED

- B به‌طور کامل، شامل Mount `tmpfs` روی مسیر ناموجود با `read_only` (NOT TESTED).
- `docker compose up -d app` واقعی با `app-cache-init` و Rollback واقعی (NOT TESTED).
- نیاز `/tmp` برای sharp/libvips (NOT VERIFIED).
- اینکه Nginx `/_next/image` را کش نمی‌کند: در `deploy/nginx/nginx.conf` ارجاعی به `_next/image` نبود؛ فایل‌های `location` کامل خوانده نشد (INFERRED).
- رفتار ISR با `read_only` و `flush=true` بدون `tmpfs` (فقط از کد؛ NOT TESTED).
- محتوای صحیح ISR بعد از Restart با `flush=true` (NOT VERIFIED).
- اندازه فعلی کش تصاویر Production و فضای آزاد دیسک امروز (NOT VERIFIED؛ عدد دیسک از Snapshot F2 مورخ ۱۰ دسامبر).
- تعیین اینکه کدام Image در آزمون «Staging MISS→HIT» استفاده شد (NOT VERIFIED).
- تفاوت با نسخه‌های Next غیر از 15.5.0 و 16.4.6 (NOT VERIFIED).

---

## ۱۲. فایل‌ها و منابع بررسی‌شده

Repository `storefront` (`docker-migration@fb3f354`، فقط خواندن): `CLAUDE.md`، `README.md`، `AGENTS.md`، `docker-compose.prod.yml`، `docker-compose.staging.yml`، `Dockerfile`، `next.config.ts`، `scripts/deploy.sh`، `scripts/ci/image-cache-static-test.sh`، `scripts/ci/image-cache-volume-test.sh`، `.github/workflows/ci.yml`، `deploy/nginx/nginx.conf`.

Source Code Next 16.4.6 (نصب‌شده): `server/image-optimizer.js`، `server/lib/disk-lru-cache.external.js`، `server/lib/incremental-cache/file-system-cache.js`، `server/lib/incremental-cache/index.js`، `server/lib/route-cache-key.js`، `server/next-server.js`، `server/response-cache/index.js`، `server/config-shared.js`، `server/config-schema.js`.

Next 15.5.0 (تاربال npm در `/tmp`، خارج از Repository): `image-optimizer.js`، `config-shared.js`، `file-system-cache.js`.

گزارش‌های Carpet-reports/Phase-9: `F1-Discovery-Report`، `F1-ChatGPT-Runtime-Test-Report`، `F1-Final-Combined-Report`، `F2-Resource-Limits-Assessment`، `F3-Persistent-Image-Cache-Report`، و نگاه کلی به `Phase-9-Report*`.

شواهد VPS: فقط آنچه در این گزارش‌ها و پیام‌های مالک آمده؛ در این Phase دستوری روی VPS اجرا نشد.
