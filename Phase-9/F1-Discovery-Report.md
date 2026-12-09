# F1-Discovery-Report — نیازهای نوشتن در `storefront-app` برای `read_only: true`

نوع کار: فقط‌خواندنی. در مخزن `storefront` و روی VPS هیچ تغییری اعمال نشد. دستوری از طرف من روی VPS اجرا نشد (شواهد Runtime بخش ۱۱ را مالک اجرا کرده). فقط خود این گزارش در مخزن `Carpet-reports` ثبت می‌شود.
تاریخ: ۱۰ دسامبر ۲۰۲۶
نسخه ۲: شواهد Runtime از کانتینر واقعی به بخش ۱۱ و ۱۲ اضافه شد. یافته‌های Discovery قبلی حذف نشده‌اند. جایی که شواهد جدید با آن‌ها نمی‌خواند، در بخش ۱۱ اصلاح صریح آمده است.

## ۱. خلاصه نتیجه

1. **کد برنامه خودش هیچ‌جا روی دیسک نمی‌نویسد.** Upload، پردازش تصویر، Excel، FTP و Session همگی در حافظه‌اند (Static Review).
2. **تمام نوشتن‌های Runtime از خود Next.js 16.4.6 می‌آید**، نه از کد ما. سه مسیر:
   - `/app/.next/server/app` برای ISR (پیش‌فرض روشن).
   - `/app/.next/cache/images` برای کش تصاویر بهینه‌شده (پیش‌فرض روشن).
   - `/app/.next/cache/fetch-cache` برای Data Cache. برنامه از آن استفاده نمی‌کند.
3. **مشکل اصلی:** `/app/.next/server/app` فقط پوشه ISR نیست. فایل‌های کامپایل‌شده Routeها (مثل `page.js`) هم همان‌جا هستند. پس نمی‌شود روی آن `tmpfs` یا Volume گذاشت. Mount فایل‌های Build را می‌پوشاند. Named Volume هم بعد از Deployهای بعدی نسخه قدیمی Build را نگه می‌دارد. بنابراین طرح قبلی «Volume یا tmpfs برای مسیرهای ISR» (گزارش v2، F1) **برای این مسیر کار نمی‌کند**.
4. **اگر `read_only: true` بدون تغییر دیگر فعال شود،** طبق سورس Next خطای نوشتن گرفته و فقط Warning ثبت می‌شود. برنامه کرش نمی‌کند، اما کش دیسکی ISR و تصاویر کار نمی‌کند (آخرین صفحه سالم فقط در حافظه می‌ماند). این رفتار روی VPS اجرا نشده: **NOT VERIFIED**.
5. **ریسک مهم برای `ISR_STRICT`:** با کش فقط در حافظه، بعد از Restart کانتینر هنگام قطع DB فقط نسخه Build-time (ساخته‌شده با DB ساختگی) در دسترس است، نه آخرین صفحه سالم.
6. **پیشنهاد:** گزینه‌های بخش ۸. هیچ‌کدام اعمال نشده.
7. **اصلاح بر پایه شواهد Runtime (بخش ۱۱):** مسیر واقعی نوشتن ISR در کانتینر `/app/.next/server/route-cache` است، نه `/app/.next/server/app`. این را در Discovery اول ندیده بودم. `server/app` شامل Build Artifacts (حدود ۲۰ MB) است و نباید پوشانده شود.

## ۲. وضعیت Git و Commit

- Branch: `docker-migration`. HEAD: `f45c923f918883eb2b4fe94c1d600634828b1f0f`. برابر `origin/docker-migration`.
- `git status`: پاک (۰ تغییر).
- `CLAUDE.md`، `README.md` و `docs/` بررسی شدند (بخش‌های مربوط). `AGENTS.md` می‌گوید مستندات Next را از `node_modules/next/dist/docs/` بخوان. چون `node_modules` در این Sandbox نیست، بسته `next@16.4.6` را (نسخه دقیق `package.json`) فقط در پوشه موقت `/tmp` (خارج از مخزن) دانلود کردم و سورس و مستندات همان نسخه را خواندم.
- نسخه‌ها: Next `16.4.6`، React `19.2.8`، sharp `0.35.6`، Node `>=24 <25`. (مسترپرامپت هنوز «Next 16.3» می‌گوید و قدیمی است.)

## ۳. جدول مسیرهای فایل‌سیستم

شواهد: **SR** = بازبینی ایستای کد برنامه، **NS** = سورس/مستند Next.js 16.4.6، **DF** = Dockerfile/Compose. هیچ‌کدام تست Runtime نیستند.

| مسیر | چه چیزی می‌نویسد | زمان | وضعیت | شاهد |
|---|---|---|---|---|
| `/app/.next/server/app/**` (`.html`، `.rsc`، `.meta`، `.body`) | ISR (`FileSystemCache`) در Revalidate و هنگام «promote seed» | Runtime | **NOT VERIFIED** (در Discovery اول REQUIRED ثبت شده بود؛ شواهد Runtime فقط `route-cache` را نشان داد، بخش ۱۱) | NS: `file-system-cache.js` |
| `/app/.next/server/route-cache/**` | Scoped response artifacts ISR | Runtime | **REQUIRED** (با `isrFlushToDisk=true`؛ حدود ۷۴۰ KB مشاهده شد) | Runtime: `docker diff` (گزارش کاربر) + NS |
| `/app/.next/cache/images/**` | Image Optimizer (`writeToCacheDir`) | Runtime | **REQUIRED** فقط اگر کش دیسکی تصاویر خواسته شود | NS: `image-optimizer.js` |
| `/app/.next/cache/fetch-cache/**` | Data Cache برای `fetch` کش‌شده | Runtime | **NOT REQUIRED** | SR: فقط `fetch` به sms، زرین‌پال، سپهر (POST) و Warm-up با `no-store` |
| `/app/.next/cache` (سایر، مثل `use cache`) | `use cache` | Runtime | **NOT REQUIRED** | SR: در `src` هیچ `use cache` نیست |
| `/tmp` | کتابخانه‌ها و libvips | Runtime | **NOT VERIFIED** | NS: Next در Runtime از `tmpdir` استفاده نمی‌کند. sharp/libvips ممکن است برای تصویر بزرگ فایل موقت بسازد؛ اثبات نشده |
| `/app` (ریشه و HOME کاربر) | چیزی | — | **NOT REQUIRED** (SR) / ریشه `/app` متعلق به root است | DF |
| `/app/.next/static`، `/app/public` | هیچ (فقط خواندنی) | — | **NOT REQUIRED** | DF |
| دیسک محلی برای Upload | هیچ | — | **NOT REQUIRED** | SR |
| لاگ محلی | هیچ (stdout و `json-file` Docker) | — | **NOT REQUIRED** | DF + SR |
| Session، Rate Limit، OTP | هیچ روی دیسک | — | **NOT REQUIRED** | SR (JWT با `jose`، DB) |
| Build-time (`.next/**` در Stage Builder) | `next build` | Build | **NOT REQUIRED** در Runtime | DF |

مالکیت (DF): `chown -R nextjs:nodejs /app/.next` و `COPY --chown`. پوشه `/app/.next/cache` در Image خالی است.

## ۴. مسیرهای ضروری برای نوشتن

با تنظیمات فعلی (`next.config.ts` هیچ `experimental` یا `images.maximumDiskCacheSize` ندارد):

1. **`/app/.next/server/app`** — فقط وقتی `experimental.isrFlushToDisk` برابر `true` (پیش‌فرض `true`) است. شش صفحه ISR با `revalidate = 60` (`/`، `/about`، `/categories`، `/faq`، `/terms`، `/contact`) و Route داخلی Warm-up (`revalidatePath` روی همین شش مسیر) آن را می‌نویسند. در حالت `minimalMode` این Flush خاموش است؛ برنامه در آن حالت اجرا نمی‌شود.
2. **`/app/.next/cache/images`** — فقط وقتی `isrFlushToDisk` برابر `true` و `maximumDiskCacheSize` برابر `0` نباشد. `next/image` در ۳۰ فایل استفاده می‌شود و فقط ۲ مورد `unoptimized` است.

هر دو با پیکربندی فعلی فعال‌اند. اگر هیچ‌یک نوشته نشود، برنامه بدون خطای کشنده ادامه می‌دهد (بخش ۶).

## ۵. مسیرهای احتمالی و تأییدنشده

- **`/tmp`:** NOT VERIFIED. راه اثبات: `docker diff` روی کانتینر زنده (بخش ۱۰).
- **فایل موقت libvips/sharp برای تصاویر بزرگ** (سقف برنامه ۴۰ مگاپیکسل در Upload): NOT VERIFIED.
- **نوشتن Node یا کتابخانه‌ها در `HOME` (برابر `/app`، متعلق به root):** NOT VERIFIED. بعید است، ولی ثابت نشده.
- **رفتار `getOrInitDiskLRU` (کش تصاویر) در FS فقط‌خواندنی:** `initCacheEntries` با `readdir(...).catch(() => [])` شکست را می‌خورد. بقیه مسیر LRU را نخوانده‌ام: NOT VERIFIED.
- **`maximumDiskCacheSize` تنظیم‌نشده:** مستند Next می‌گوید پیش‌فرض ۵۰٪ فضای خالی دیسک در زمان Startup است. روی دیسک ۸۹ GB یعنی سقف نظری حدود چند ده GB در لایه نوشتنی کانتینر. این الان روی VPS مشکل بالقوه است (حتی بدون `read_only`). مقدار واقعی روی VPS NOT VERIFIED.

## ۶. بررسی ISR و Image Optimization

### ISR
- روش کار (NS): ابتدا در حافظه (`memoryCache`، پیش‌فرض ۵۰ MB) و بعد با `writeFileAtomic` روی دیسک. مسیر ریشه: `<distDir>/server/app` برای صفحات و Route handlerها؛ `<distDir>/cache/fetch-cache` برای Data Cache.
- **خطای نوشتن:** `set()` در `incremental-cache/index.js` خطا را می‌گیرد و فقط `console.warn('Failed to update prerender cache ...')` می‌زند. پس در FS فقط‌خواندنی: بدون کرش، کش حافظه کار می‌کند، کش دیسکی نه. (طبق سورس؛ اجرای واقعی NOT VERIFIED.)
- **کش دیسکی بعد از Restart:** در حالت فعلی (لایه نوشتنی) با `docker restart` می‌ماند و با ساخت دوباره کانتینر (`update.sh`) از بین می‌رود. بعد از Deploy، `warmup` صفحات را دوباره از DB می‌سازد.
- **`ISR_STRICT`:** (SR، `isr-strict.ts` و Dockerfile) در Runtime خطای DB را دوباره Throw می‌کند تا Next آخرین نسخه سالم را نگه دارد. Build با Mongo ساختگی انجام می‌شود، پس صفحات Build-time داده خالی دارند. با کش فقط‌حافظه، Restart در زمان قطع DB یعنی برگشت به آن نسخه خالی. تحلیل ایستا است؛ اجرا نشده.
- **امکان `tmpfs`/Volume برای `.next/server/app`:** نه (تأیید نسبی با شواهد Runtime در بخش ۱۱: این پوشه حدود ۲۰ MB Build Artifact دارد). دلیل: فایل‌های کامپایل‌شده Route در همان پوشه‌اند. این مورد از ساختار Standalone و خروجی Build است؛ ساختار دقیق پوشه را روی Image واقعی نخوانده‌ام (فقط از رفتار `FileSystemCache` و ساختار `.next/server/app` در Next استنباط کرده‌ام): **NOT VERIFIED روی Image واقعی**. برای اثبات: `docker run --rm --entrypoint ls <image> /app/.next/server/app`.
- **راه جایگزین رسمی:** `experimental.isrFlushToDisk: false` (در `config-shared.js`، پیش‌فرض `true`) یا `cacheHandler` سفارشی (مستند `incrementalCacheHandlerPath`).

### Image Optimization
- مسیر واقعی: `/app/.next/cache/images` (`join(distDir, 'cache', 'images')`).
- شرط کش دیسکی (NS): `!cacheHandler && images.maximumDiskCacheSize !== 0 && experimental.isrFlushToDisk`. پس `isrFlushToDisk: false` کش دیسکی تصاویر را هم خاموش می‌کند.
- خطای نوشتن: `_log.error('Failed to write image to cache ...')` و ادامه. تصویر سرو می‌شود ولی هر بار دوباره بهینه می‌شود (هزینه CPU).
- `cacheHandler` سفارشی کش دیسکی تصاویر را کنار می‌گذارد و `maximumDiskCacheSize` را نادیده می‌گیرد.
- Volume مستقل برای `/app/.next/cache/images` امکان‌پذیر و امن است، چون این پوشه در Image خالی است.
- منبع تصویر: `remotePatterns` فقط `media.saghatchi.ir`. نمونه‌های بهینه‌شده روی دیسک کانتینر می‌مانند، فایل اصلی روی ParsPack.

## ۷. بررسی Upload و فایل‌های موقت (SR)

- **`POST /api/v1/uploads`:** بدنه در حافظه (`MAX_REQUEST_BYTES` ≈ ۱۰ MiB + ۶۴ KiB)، `sharp(input, { limitInputPixels: 40_000_000 })` از Buffer، نتیجه Buffer. هیچ `fs`، هیچ `/tmp`.
- **FTP (`src/lib/media/ftp-storage.ts`):** `Readable.from([bytes])` و `uploadFrom(..., temporaryPath)`. `temporaryPath` مسیر **روی سرور FTP** است، نه محلی. تنها import مرتبط `node:stream`.
- **Excel (`parse-excel.ts`):** `workbook.xlsx.load(buffer)` از Buffer. بدون فایل.
- **`src/lib/reviews/images.ts`:** `sharp(bytes)` از Buffer.
- **کل `src` (غیرتست):** هیچ import از `fs`، `os`، `child_process` و هیچ `writeFile`، `createWriteStream`، `mkdtemp`. تنها `fs` در `src/test/integration/guard.ts` است (تست؛ خارج از Runtime).
- **`next/font/local`:** Build-time.
- **Cron و Warm-up:** `docker exec -i storefront-app node - <job> < run-cron.mjs`، یعنی اسکریپت از stdin خوانده می‌شود، بدون نوشتن فایل. Warm-up با `revalidatePath` مسیر ISR (بخش ۴) را فعال می‌کند.
- **فایل موقت داخلی libvips برای تصاویر بسیار بزرگ:** NOT VERIFIED.
- **Next و `request.formData()`:** از سورس Next هیچ `tmpdir`/`mkdtemp` در Runtime پیدا نشد (grep روی `dist/server`، به‌جز مسیرهای dev/test). پردازش Upload در Next در حافظه است.

## ۸. پیشنهاد معماری Docker Read-only (طرح، نه پیاده‌سازی)

**محدودیت اصلی:** نمی‌توان `.next/server/app` را Mount کرد (بخش ۶). پس سه گزینه:

| گزینه | شرح | مزیت | هزینه و ریسک |
|---|---|---|---|
| **A** | `read_only: true` + `tmpfs /tmp` + Volume یا tmpfs برای `/app/.next/cache`، بدون تغییر Next | بدون تغییر کد | ISR فقط در حافظه و با Warning در لاگ هر Revalidate؛ `ISR_STRICT` بعد از Restart ضعیف می‌شود. **پیشنهاد نمی‌شود.** |
| **B** | A + `experimental.isrFlushToDisk: false` در `next.config.ts` | بدون Warning؛ رفتار روشن و قابل‌پیش‌بینی؛ تغییر یک خطی | ISR فقط در حافظه؛ کش دیسکی تصاویر هم خاموش می‌شود (هزینه CPU). می‌شود کش `/_next/image` را در Nginx گذاشت. مسئله `ISR_STRICT` بعد از Restart می‌ماند. |
| **C** | `cacheHandler` سفارشی که ISR و تصاویر را در یک پوشه Volume جدا (مثلاً `/cache`) می‌نویسد | هم `read_only` هم پایداری کش | بیشترین کد و تست؛ باید با `ISR_STRICT` و Warm-up سنجیده شود |

**ترکیب‌های پیشنهادی Compose (فقط طرح):**
```yaml
app:
  read_only: true
  tmpfs:
    - /tmp:rw,noexec,nosuid,size=64m,uid=1001,gid=1001
  # فقط در گزینه A یا C (یا B اگر کش تصاویر دیسکی بماند):
  volumes:
    - app_next_cache:/app/.next/cache      # در Image خالی است؛ مالک 1001:1001
```
`/app/.next/cache` در Image خالی است، پس Named Volume (یا tmpfs) روی آن امن است. در گزینه B با `isrFlushToDisk:false` شاید حتی همین هم لازم نباشد.

پیشنهاد اولیه من برای تصمیم مالک: **B** (ساده و بی‌ریسک‌ترین نسبت به تغییر)، به‌علاوه تنظیم صریح `images.maximumDiskCacheSize` اگر کش دیسکی نگه داشته شود، و ارزیابی کش `/_next/image` در Nginx. پیش از انتخاب، مسئله `ISR_STRICT` بعد از Restart باید با مالک روشن شود.

## ۹. ریسک‌ها و موارد NOT VERIFIED

**NOT VERIFIED (هیچ‌کدام روی Image یا کانتینر واقعی اجرا نشده):**
1. رفتار واقعی برنامه با `read_only: true` (Warning در لاگ، `EROFS`، یا خطای دیگر).
2. ساختار واقعی `/app/.next/server/app` در Image (فقط استنباط).
3. وجود هر نوشتن در `/tmp` یا `HOME` (sharp، libvips، Node).
4. مسیر کامل `getOrInitDiskLRU` در FS فقط‌خواندنی.
5. اندازه فعلی `/app/.next/cache/images` و مقدار مؤثر `maximumDiskCacheSize` روی VPS.
6. اینکه Next در Docker standalone هنگام Startup چیزی می‌نویسد (سورس `server.js` تولیدشده بررسی نشد).
7. اثر `read_only` روی `docker exec ... node -` (Cron و Warm-up): احتمالاً بی‌اثر، ولی تست نشده.

**ریسک‌ها:**
- با `read_only` ساده، ضعف `ISR_STRICT` بعد از Restart (بخش ۶).
- کش تصاویر بدون سقف صریح روی دیسک (۵۰٪ فضای خالی).
- گزینه C پیچیدگی و هزینه نگهداری دارد.
- هر Mount روی `.next/server/app` Image را می‌شکند.

## ۱۰. برنامه تست عملی Staging

اجرا فقط روی Staging یا کپی، با تأیید مالک. بخش ۱ فقط‌خواندنی و ایمن است و می‌توانید همین حالا اجرا کنید.

1. **شواهد فقط‌خواندنی روی کانتینر فعلی (بدون تغییر):**
   ```bash
   sudo docker diff storefront-app            # فایل‌های تغییرکرده نسبت به Image
   sudo docker exec storefront-app du -sh /app/.next/cache /app/.next/server/app 2>&1
   sudo docker run --rm --entrypoint ls ghcr.io/mohamadpersboy/storefront:$(cat /opt/storefront/state/current) -la /app/.next/server/app | head
   ```
   (آخری یک کانتینر موقت از همان Image می‌سازد که فقط `ls` می‌زند. اگر آن را روی VPS زنده نمی‌خواهید، فرمان `docker create` را روی Staging اجرا کنید.)
2. روی Staging، کانتینر Image همان Tag با `read_only: true` و `tmpfs /tmp` بالا بیاید (گزینه A یا B).
3. صفحات ISR را فراخوانی کنید و بعد Warm-up (`warmup.sh`) را اجرا کنید. لاگ را برای `Failed to update prerender cache`، `EROFS`، `Failed to write image` بگردید (فقط شمارش و خط‌های بدون Secret).
4. چند تصویر `next/image` را دو بار بگیرید و رفتار کش را بسنجید.
5. Upload یک تصویر بزرگ (نزدیک ۴۰ مگاپیکسل) و بررسی `docker diff` و `/tmp`.
6. شبیه‌سازی قطع DB و `docker restart` برای سنجش `ISR_STRICT` (محتوا سالم می‌ماند یا خالی می‌شود).
7. اجرای دستی Cron (`cron-run.sh`) و Warm-up زیر `read_only`.
8. تنها پس از همه نتایج سبز، تصمیم مالک برای Production.

## ۱۱. Runtime Evidence — 2026-12-10

**منبع و محدودیت اعتماد:** این شواهد را مالک پروژه روی کانتینر واقعی `storefront-app` اجرا و نتیجه را برای من نوشته است. من خروجی خام `docker diff`، فایل `required-server-files.json` و سورس نصب‌شده روی VPS را مستقیم ندیده‌ام. موارد «سورس Next» را با سورس `next@16.4.6` که خودم در Discovery اول خوانده بودم تطبیق دادم. هیچ تست تغییردهنده‌ای اجرا نشد و در مخزن و VPS چیزی تغییر نکرد.

### ۱۱.۱ مسیر واقعی ISR Cache

- `docker diff` نشان داد Next در Runtime در `/app/.next/server/route-cache` فایل می‌سازد (حدود ۷۴۰ KB).
- `/app/.next/server/app` شامل Build Artifacts و حدود ۲۰ MB است. پس نباید با Volume یا tmpfs پوشانده شود.
- **اصلاح Discovery اول:** من `/app/.next/server/app` را مسیر نوشتن ISR ثبت کرده بودم. سورس Next همان‌جا برای کلیدهای عادی می‌نویسد، ولی برای «Scoped response artifacts» ریشه را `serverDistDir` می‌گذارد و زیرپوشه `route-cache` را می‌سازد. کدش را دیده بودم (`getFilePath`) ولی نتیجه را به مسیر Runtime ربط نداده بودم. شواهد Runtime درست‌تر است.
- **آنچه ثابت نشده:** در شواهدی که به من رسید فقط `route-cache` ذکر شده. اینکه در `server/app` هیچ نوشتنی رخ نمی‌دهد (مثلاً در `promoteSeed` یا ISR کلیدهای دیگر) را مستقل تأیید نکرده‌ام: **NOT VERIFIED**. این مقدار مشاهده‌ای یک بازه زمانی خاص است، نه همه سناریوهای ISR.
- **پیامد طراحی (مشاهده، نه توصیه جدید):** چون `route-cache` زیرپوشه‌ای جدا و فقط Runtime است، Mount روی آن به‌تنهایی بدون پوشاندن Build Artifacts ممکن به‌نظر می‌رسد. این هنوز تست نشده. گزینه B همچنان پیشنهاد شما برای Staging است و این مسیر را به آن اضافه نکرده‌ام.

### ۱۱.۲ کنترل `isrFlushToDisk` (Next.js 16.4.6)

- پیش‌فرض `experimental.isrFlushToDisk` برابر `true` است و به `flushToDisk` در Incremental Cache می‌رسد.
- در `FileSystemCache.set()` ابتدا داده در Memory Cache قرار می‌گیرد، سپس اگر `flushToDisk` خاموش باشد نوشتن دیسک متوقف می‌شود.
- `promoteSeed()` هم با `flushToDisk` خاموش کپی Seed ساخت را انجام نمی‌دهد.
- سورس این رفتار را در Discovery اول هم خوانده بودم (`file-system-cache.js`، خطوط `set` و `promoteSeed`) و با گزارش کاربر یکی است.

### ۱۱.۳ کنترل کش دیسکی Image Optimizer

- کش دیسکی پیش‌فرض فقط وقتی فعال است که Custom Cache Handler نباشد، `images.maximumDiskCacheSize !== 0` باشد و `experimental.isrFlushToDisk` فعال باشد. این با شرطی که در Discovery اول از `image-optimizer.js` خوانده بودم یکی است.
- با `isDiskCacheEnabled` غیرفعال، `set()` پیش از عملیات فایل برمی‌گردد (در Discovery اول دیده بودم). برای `get()` هم گزارش کاربر همین را می‌گوید؛ خودم آن را نخوانده‌ام.
- نتیجه: `isrFlushToDisk: false` باید هم کش دیسکی ISR و هم کش دیسکی پیش‌فرض تصاویر را خاموش کند. این هنوز Runtime تست نشده.

### ۱۱.۴ تنظیمات واقعی کانتینر (`required-server-files.json`)

- `isrFlushToDisk: true`
- `images.customCacheHandler: false`
- `images.unoptimized: false`
- `images.maximumDiskCacheSize`: تعریف نشده
- `cacheHandler: null`، `cacheHandlers: {}`، `NEXT_CACHE_HANDLER_PATH`: تنظیم نشده

نتیجه: Custom Cache Handler فعال نیست. این تأیید می‌کند که تنظیمات واقعی همان پیش‌فرض‌ها هستند و مقدار `maximumDiskCacheSize` که در بخش ۵ ریسک ثبت کرده بودم (پیش‌فرض ۵۰٪ فضای خالی) در کانتینر واقعی هم تنظیم نشده است. اندازه فعلی `/app/.next/cache/images` گزارش نشد.

### ۱۱.۵ توصیه فعلی (بدون تغییر)

گزینه B برای آزمون کنترل‌شده در Staging: `read_only: true`، `tmpfs` برای `/tmp`، `experimental.isrFlushToDisk: false`، و بدون Mount روی `/app/.next/server/app`. این فقط برای آزمایش است و اعمال نشده.

**محدودیت مهم:** با Restart کانتینر، Memory Cache از بین می‌رود. اگر MongoDB در دسترس نباشد، تضمینی برای بازیابی آخرین نسخه موفق ISR نیست. `ISR_STRICT` باید در آزمون Staging با قطع DB و Restart بررسی شود.

## ۱۲. جدول Verified / NOT VERIFIED

«Verified (Runtime)» یعنی نتیجه از کانتینر واقعی به‌دست مالک گزارش شده و من مستقل ندیده‌ام. «Verified (سورس)» یعنی سورس Next.js 16.4.6 را خودم خوانده‌ام.

| مورد | وضعیت | منبع |
|---|---|---|
| نوشتن Runtime ISR در `/app/.next/server/route-cache` (~740 KB) | Verified (Runtime) | `docker diff` |
| `/app/.next/server/app` شامل Build Artifacts (~20 MB) | Verified (Runtime) | گزارش کاربر |
| نبود نوشتن Runtime در `server/app` | NOT VERIFIED | شاهد کافی نیست |
| پیش‌فرض `isrFlushToDisk=true` و مقدار واقعی کانتینر | Verified (Runtime + سورس) | `required-server-files.json` + `config-shared.js` |
| `set()` اول حافظه و بعد دیسک؛ `promoteSeed` وابسته به `flushToDisk` | Verified (سورس) | `file-system-cache.js` |
| شرط‌های کش دیسکی تصاویر (سه شرط) | Verified (سورس) | `image-optimizer.js` |
| `get()` تصاویر بدون کش دیسکی زود برمی‌گردد | NOT VERIFIED (توسط من) | فقط گزارش کاربر |
| Custom Cache Handler فعال نیست | Verified (Runtime) | `required-server-files.json` |
| `maximumDiskCacheSize` تنظیم نشده | Verified (Runtime) | `required-server-files.json` |
| اندازه فعلی `/app/.next/cache/images` | NOT VERIFIED | گزارش نشده |
| غیرفعال‌شدن کش ISR و تصاویر با `isrFlushToDisk:false` در عمل | NOT VERIFIED | تست Runtime نشده |
| رفتار کامل برنامه با `read_only: true` | NOT VERIFIED | تست نشده |
| رفتار ISR پس از غیرفعال‌کردن Disk Flush | NOT VERIFIED | تست نشده |
| رفتار Image Optimizer بدون کش دیسکی (هزینه CPU) | NOT VERIFIED | تست نشده |
| نوشتن sharp/libvips در `/tmp` | NOT VERIFIED | تست نشده |
| رفتار Upload در شرایط واقعی | NOT VERIFIED | تست نشده |
| Warm-up و Cron با فایل‌سیستم Read-only | NOT VERIFIED | تست نشده |
| `ISR_STRICT` پس از Restart و قطع MongoDB | NOT VERIFIED | تست نشده |
| Mount روی `route-cache` به‌تنهایی بدون اثر بر Build | NOT VERIFIED | استنباط، تست نشده |

---

فقط گزارش به‌روزرسانی شد. هیچ تغییری در Dockerfile، Compose، `next.config.ts`، کد یا VPS اعمال نشد. برای Runtime Test یا شروع F2 منتظر تأیید مالک می‌مانم.
