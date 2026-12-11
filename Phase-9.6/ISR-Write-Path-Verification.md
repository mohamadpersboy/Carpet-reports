# Phase 9.6 — ISR Write-Path Verification (فقط خواندنی)

تاریخ: ۱۱ دسامبر ۲۰۲۶ | `storefront@docker-migration` HEAD `fb3f354` | Next.js **16.4.6** (نسخه نصب‌شده و `package.json` یکی است).
هیچ فایلی در `storefront` تغییر نکرد (`git status` تمیز)، هیچ دستوری روی VPS اجرا نشد، هیچ Container یا Volume ساخته نشد.
مسیرها نسبت به `node_modules/next/dist/server/`. برچسب‌ها: `VERIFIED` (Source Code/فایل/Build محلی) · `INFERRED` · `NOT VERIFIED` · `NOT TESTED`.

---

## ۱. Executive Summary

1. **برای این برنامه، `server/route-cache` تنها مسیر نوشتن ISR در Runtime است.** هر `set()` پاسخ (صفحه/Route Handler) همیشه کلید محدوده‌دار `/route-cache/...` می‌سازد و `getFilePath` آن را به `<serverDistDir>/route-cache/` می‌برد. `VERIFIED`.
2. **`server/app` و `server/pages` در Runtime فقط خوانده می‌شوند** (Seed ساخته‌شده در Build). `promoteSeed` از آن‌ها می‌خواند و در `route-cache` می‌نویسد؛ فایل Build را تغییر نمی‌دهد. `VERIFIED`.
3. **اصلاح Phase 9.5:** ردیف «ISR با کلیدهای عادی در `server/app`» در آن گزارش، مسیر نوشتن را بیش‌ازحد گسترده نشان می‌داد. در 16.4.6 کلیدهای عادی فقط **خوانده** می‌شوند (Seed قدیمی)، نه نوشته.
4. در کل `dist/server` هیچ نویسنده فایل دیگری برای مسیر Production پیدا نشد، جز `fetch-cache` (برنامه از آن استفاده نمی‌کند) و تصاویر (F3). `.rscinfo` فقط در Build/Dev نوشته می‌شود. `VERIFIED`.
5. **سناریوی A (فقط `tmpfs` روی `/app/.next/server/route-cache`) کافی است** و فایل‌های Build را نمی‌پوشاند، چون این پوشه در Image وجود ندارد. سناریوی B عملی است، ولی فقط به‌صورت «A + `/tmp` در صورت لزوم». Mount روی `server/app` یا `server/pages` **ممنوع** است.
6. Custom Cache Handler (C) راهکار رسمی است، ولی بیشتر از A هزینه دارد و ریسک کارکرد Seed را اضافه می‌کند؛ **پیشنهاد نمی‌شود**.
7. همه این‌ها از کد استنتاج شده‌اند؛ **هیچ‌کدام روی Docker با `read_only` تست نشده است** (`NOT TESTED`).

---

## ۲. نسخه دقیق Next.js

| مورد | مقدار | برچسب |
|---|---|---|
| `package.json` | `"next": "16.4.6"` | VERIFIED |
| نسخه نصب‌شده | `16.4.6` (`require('next/package.json').version`) | VERIFIED |
| Build محلی (Node 22) | `output: standalone`، `distDir: .next`، `cacheHandler: null`، `cacheMaxMemorySize: 52428800`، `isrFlushToDisk: true` در `required-server-files.json` | VERIFIED |
| `next.config.ts` | `cacheHandler`، `cacheHandlers`، `distDir` تنظیم نشده‌اند | VERIFIED |

---

## ۳. مسیر کامل اجرای ISR

1. `next-server.js:603-612` ساخت `IncrementalCache`: `cacheHandler` از Config خوانده می‌شود (خط ۶۰۵، مسیر نسبت به `distDir`). `fs: this.getCacheFilesystem()` (خط ۸۹۵-۸۹۶) همیشه `nodeFs` است. `flushToDisk: !minimalMode && isrFlushToDisk` (خط ۶۲۰). `serverDistDir = join(distDir,'server')` (خط ۱۴۱۸).
2. `incremental-cache/index.js:96-111` انتخاب Handler: بدون `cacheHandler` و بدون Global Handler، `FileSystemCache` استفاده می‌شود.
3. خواندن: `index.js:352-359` برای هر نوع غیر `FETCH`، `storageKey = getRouteCacheKey(cacheKey, route)` است.
4. نوشتن: `index.js:520-528` همین منطق برای `set()`؛ اگر `route` نباشد `InvariantError` می‌دهد (خط ۵۲۵). فراخوانی Handler در `try/catch` است و خطا فقط `console.warn('Failed to update prerender cache for', …)` می‌شود (خط ۵۴۵-۵۵۱). `VERIFIED`.
5. `route-cache-key.js:36,~50-60`: `ROUTE_CACHE_DIRECTORY='route-cache'`؛ کلید = `/route-cache/<kind>/<sha256(sourceRoute)>/$<pathname>`. `VERIFIED`.
6. `file-system-cache.js`:
   - `get()` (خط ~۱۰۵): اول حافظه، بعد دیسک. برای کلید `/route-cache/` اگر فایل اولیه نبود، به Seed قدیمی (`legacyKey`) نگاه می‌کند (خط ~۱۲۴-۱۴۴) و `beginSeedRead` می‌زند.
   - `promoteSeed()` (خط ۳۳۰-۳۸۸): فقط اگر `flushToDisk` باشد.
   - `set()` (خط ~۳۹۱-۴۶۸): اول حافظه، بعد `if (!this.flushToDisk || !data) return;` (خط ۴۰۴)، بعد `MultiFileWriter`.
   - `getFilePath()` (خط ۴۶۹-۴۹۷): تعیین ریشه.

---

## ۴. فهرست تمام مسیرهای Runtime Write

| مسیر | نویسنده (فایل:خط) | شرط | در این برنامه | برچسب |
|---|---|---|---|---|
| `/app/.next/server/route-cache/**` | `FileSystemCache.set` (`:404-465`)، `promoteSeed` (`:369-377`) | `flushToDisk=true` | بله؛ ۶ مسیر ISR (`/`، `/about`، `/categories`، `/contact`، `/faq`، `/terms`، همگی `revalidate=60`) + `revalidatePath` در Warm-up | VERIFIED (کد + Build محلی) |
| `/app/.next/cache/images/**` | `image-optimizer.js:348,458` | `flush=true` و `maximumDiskCacheSize≠0` | بله (F3) | VERIFIED |
| `/app/.next/cache/fetch-cache/**` | `getFilePath` `:472-476` برای `FETCH` | `flush=true` و `fetch` کش‌شونده | **خیر**: در `src` هیچ `force-cache`/`next:{revalidate}` پیدا نشد؛ `use cache` و `unstable_cache` هم نیست | VERIFIED (grep) |
| `/app/.next/server/app/**` | `getFilePath` `:481-483` | فقط کلید **بدون** پیشوند `/route-cache/` | **هرگز در Runtime**: `set()` همیشه کلید محدوده‌دار می‌سازد (`index.js:527`) | VERIFIED |
| `/app/.next/server/pages/**` | `getFilePath` `:477-479` | فقط `kind=PAGES` و کلید بدون پیشوند | **هرگز**: پروژه Pages Router ندارد (`src/pages` نیست)؛ `server/pages` فقط `404.html`/`500.html` است | VERIFIED |
| `/app/.next/cache/.rscinfo` | `encryption-utils-server.js:39` | `loadOrGenerateKey` | فقط **Build** (`build/index.js:654`) و Dev؛ هیچ فراخوان Runtime در `next start` | VERIFIED |
| CPU Profile، Agent files، DevTools | `cpu-profile.js:49` و … | `NEXT_CPU_PROF` یا Dev | خیر | VERIFIED |
| `/tmp` | نامشخص (sharp/libvips) | تصویر بزرگ | نامعلوم | NOT VERIFIED |

روش یافتن: جست‌وجوی `writeFile|mkdirSync|createWriteStream|appendFile` در همه `dist/server/**` و بررسی هر فایل یافت‌شده. `dist/compiled` (کتابخانه‌های بسته‌بندی‌شده) و پکیج‌های جانبی بررسی نشدند.

---

## ۵. تفاوت Seed و Runtime Cache

| ویژگی | Seed (Build) | Runtime Cache |
|---|---|---|
| مسیر | `server/app/<route>.{html,rsc,meta,segments}` (حدود 20 MB در Build محلی) | `server/route-cache/<kind>/<hash>/$<path>.{html,rsc,meta,…}` |
| ایجاد | `next build` | `set()` بعد از Revalidate و `promoteSeed` در اولین خواندن |
| در Image | هست | **نیست**: `standalone/.next/server/route-cache` در Build محلی وجود ندارد (و `docker diff` مالک آن را «ساخته‌شده در Runtime» نشان داد) |
| Runtime تغییرش می‌دهد؟ | **خیر**؛ `promoteSeed` فقط `readFile` از Seed می‌کند (`:347,355,361,366,377`) و همه مقصدها `getFilePath(scopedKey)` هستند | بله |
| بعد از Restart | ثابت | با `tmpfs` پاک؛ با لایه نوشتنی تا Recreate می‌ماند |

`writeFileAtomic` (`node-fs-methods.js:23-34`) فایل موقت `<file>.<uuid>.tmp` می‌سازد، با `link()` سخت منتشر می‌کند و موقت را `unlink` می‌کند؛ پس فایل‌سیستم مقصد باید Hard Link را پشتیبانی کند (`tmpfs` پشتیبانی می‌کند؛ `INFERRED`).

---

## ۶. شرایط نوشتن در هر مسیر (پاسخ پرسش‌های الزامی)

| # | پرسش | پاسخ | برچسب |
|---|---|---|---|
| ۱ | چه چیزی در `server/route-cache` می‌نویسد؟ | هر `set()` پاسخ غیر-`FETCH` (`index.js:520-528`) با `flushToDisk=true`؛ و `promoteSeed` (`:330-377`). کلید با `/route-cache/` شروع می‌شود و `getFilePath:489-491` ریشه را `serverDistDir` می‌کند | VERIFIED |
| ۲ | چه چیزی مستقیم در `server/app` می‌نویسد؟ | فقط اگر `Handler.set` کلیدی بدون `/route-cache/` بگیرد. در 16.4.6 مسیر `IncrementalCache.set` همیشه کلید محدوده‌دار می‌سازد؛ پس هیچ نویسنده Runtime پیدا نشد | VERIFIED (برای `IncrementalCache`) |
| ۳ | `server/pages`؟ | `kind=PAGES` فقط برای Pages Router. پروژه App Router است. | VERIFIED |
| ۴ | وابستگی به نوع Route | مسیر به نوع Route بستگی ندارد؛ `kind` (APP_PAGE/APP_ROUTE/PAGES) فقط پسوند فایل را تعیین می‌کند. Root همه آن‌ها `route-cache` است. فقط `FETCH` به `cache/fetch-cache` می‌رود | VERIFIED |
| ۵ | `server/app`: Seed است یا Runtime هم می‌نویسد؟ | فقط Seed | VERIFIED |
| ۶ | `promoteSeed` فایل Build را تغییر می‌دهد؟ | خیر؛ فقط می‌خواند و در مسیر محدوده‌دار می‌نویسد (`:339,369-377`) | VERIFIED |
| ۷ | با `flush=true` همه مسیرها قابل شناسایی‌اند؟ | برای `dist/server` بله (بخش ۴). برای `dist/compiled` و کتابخانه‌ها نه | VERIFIED (محدود) / NOT VERIFIED (کامل) |
| ۸ | محدودکردن ISR به یک مسیر مستقل؟ | هم‌اکنون همین است: `route-cache` | VERIFIED |
| ۹ | API رسمی برای تغییر محل؟ | فقط `cacheHandler` (Config `config-schema.js:551` یا Env `NEXT_CACHE_HANDLER_PATH` `config-shared.js:100`)، و `distDir` که کل پوشه Build را جابه‌جا می‌کند. تنظیم مستقیمی برای مسیر ISR نیست | VERIFIED |
| ۱۰ | Custom Cache Handler؟ | ممکن است؛ هزینه در بخش ۷-C | VERIFIED/INFERRED |

---

## ۷. سناریوها

### A — فقط `tmpfs` روی `/app/.next/server/route-cache`
- ISR: در حافظه + `tmpfs`؛ `promoteSeed` و `set` موفق می‌شوند. `INFERRED`، `NOT TESTED`.
- فایل‌های Build: محافظت‌شده؛ مسیر Mount در Image وجود ندارد (`VERIFIED` Build محلی) و Mount فقط همان زیرپوشه را می‌پوشاند.
- `read_only: true`: حفظ می‌شود.
- Restart/Recreate: محتوای ISR تازه‌شده پاک و به Seed برمی‌گردد؛ رفتار قابل‌قبول و مشابه F1 (شاهد Staging: بعد از Restart اولین پاسخ `STALE`). `VERIFIED` برای `flush=false`؛ برای `tmpfs` `INFERRED`.
- Deploy/Rollback: کم‌ریسک. هر Image (حتی قدیمی) با همان Mount کار می‌کند چون مسیر در Image نیست.
- نیاز به تست: Mount روی مسیر ناموجود با `read_only`، مالکیت 1001، سقف حجم، ISR واقعی با بدنه، لاگ.

### B — `route-cache` + مسیرهای دیگری که «واقعاً» لازم‌اند
شواهد فقط یک مسیر دیگر احتمالی می‌دهند:
- `/tmp`: لازم بودنش `NOT VERIFIED`. اگر Staging نشان دهد، `tmpfs /tmp` اضافه شود (الگوی Staging فعلی).
- `cache/fetch-cache`: لازم نیست (برنامه استفاده نمی‌کند). اگر نوشته شود، خطا فقط هشدار است (`index.js:550`).
- `server/app`، `server/pages`، `.next/server`، `.next/cache`: **Mount نشوند**؛ Seed را می‌پوشانند (20 MB فایل Build) و هیچ نوشتنی در آن‌ها نیست.
پس B عملاً = A + `/tmp` (در صورت نیاز). همه معیارها مانند A.

### C — Custom Cache Handler
- راه رسمی: `cacheHandler: './handler.js'` (مسیر نسبت به `distDir`، `next-server.js:605`). باید در Standalone Trace قرار بگیرد و Class با `get/set/revalidateTag/resetRequestCache` پیاده شود.
- مشکل: Seed (`legacyKey`، `beginSeedRead`، `promoteSeed`) داخل `FileSystemCache` است. Handler سفارشی باید این منطق را دوباره بسازد، وگرنه بعد از هر Start، صفحه ISR بدون Seed خوانده نمی‌شود و رندر با DB لازم می‌شود (برخلاف هدف `ISR_STRICT`). `INFERRED`.
- ارث‌بری از کلاس داخلی `file-system-cache` با Override `getFilePath` ممکن است، ولی به API داخلی وابسته است و با ارتقای Next می‌شکند. `INFERRED`.
- `read_only` حفظ می‌شود فقط اگر Handler در `tmpfs`/Volume بنویسد؛ پس به Mount هم نیاز دارد.
- هزینه: Dockerfile/`next.config.ts`، تست جدید، ریسک ارتقا. **پیشنهاد نمی‌شود.**

---

## ۸. امکان حفظ `read_only: true` و جزئیات Docker/Mount

| پرسش | پاسخ | برچسب |
|---|---|---|
| `tmpfs` روی مسیر ناموجود | Docker مسیر Mount را در rootfs می‌سازد و روی آن Mount می‌کند. F3 همین کار را با Volume روی `/app/.next/cache/images` (ناموجود در Image) با rootfs نوشتنی انجام داد و موفق بود | VERIFIED (F3، rootfs نوشتنی) / INFERRED + NOT TESTED (با `read_only`) |
| پوشاندن فایل‌های Build | فقط همان زیرپوشه را می‌پوشاند. `route-cache` در Image نیست، پس چیزی پوشانده نمی‌شود | VERIFIED (Build محلی) |
| زیرمسیرهای داده بدون پوشاندن فایل ضروری | بله: `server/route-cache` و `cache/images` هر دو زیرمسیر جدا و خالی هستند | VERIFIED |
| مالکیت 1001:1001 | برای `tmpfs` با گزینه `uid=1001,gid=1001,mode=…` (الگوی `docker-compose.staging.yml` برای `/tmp` موجود است؛ مالکیت واقعی بررسی نشد). برای Volume همان `app-cache-init` | INFERRED (tmpfs) / VERIFIED (Volume F3) |
| حافظه | `tmpfs` در حافظه کانتینر حساب می‌شود (`INFERRED`). Production `mem_limit` ندارد (F2) و فقط `size=` سقف می‌گذارد. ISR مشاهده‌شده حدود 740 KB؛ تعداد کلیدها محدود است (۶ مسیر، بدون Dynamic Route) | VERIFIED/INFERRED |
| پر شدن `tmpfs` | `set()` خطا می‌دهد، `index.js:550` فقط هشدار می‌زند؛ ISR در حافظه ادامه دارد | INFERRED |
| `noexec,nosuid` | روی `tmpfs` داده سازگار است (دادهٔ متنی/JSON) | INFERRED |

---

## ۹. سازگاری با F3

- مسیرها جدا هستند: `/app/.next/cache/images` (Volume) و `/app/.next/server/route-cache` (`tmpfs`). تداخل ندارند. `VERIFIED` (مسیر).
- `app-cache-init` فقط `chown` روی Volume تصاویر انجام می‌دهد و به `tmpfs` ربطی ندارد.
- `isrFlushToDisk` و `maximumDiskCacheSize` در این Phase دست نخوردند. F3 به `flush=true` وابسته است و A/B هم همان را می‌خواهند: سازگار.
- Rollback: Volume در `down -v` پاک می‌شود؛ `tmpfs` همیشه تازه است. `NOT TESTED` با Compose واقعی.

---

## ۱۰. پیشنهاد معماری

**A (و در صورت نیاز A+`/tmp`)، نه C.** ترکیب کامل برای Staging:
- Image Production واقعی (`isrFlushToDisk=true`).
- `read_only: true`.
- Volume `storefront_next_image_cache` روی `/app/.next/cache/images` (F3).
- `tmpfs`: `/app/.next/server/route-cache` با `uid=1001,gid=1001,mode=0750,noexec,nosuid,size=` کوچک (مثلاً 16–32 MiB).
- `tmpfs /tmp` فقط اگر آزمون نشان داد.
- هیچ Mount روی `server/app`، `server/pages`، `.next/server` یا `.next/cache`.
- Env آزمون: `NEXT_PRIVATE_DEBUG_CACHE=1` (وجود آن در `file-system-cache.js:24` تأیید شد) برای لاگ `set/get/promote`.

آزمون Staging (اجرا با مالک؛ هیچ‌کدام اجرا نشده):
1. Baseline: `sha256sum` همه فایل‌های `server/app` و `server/pages` قبل از ترافیک.
2. Warm-up + انتظار > 60 ثانیه + چند درخواست به شش صفحه ISR؛ بررسی بدنه (محتوای واقعی با Mongo) نه فقط هدر.
3. `docker diff`: فقط مسیرهای Mount شده تغییر کنند؛ `sha256sum` دوباره: Seed بدون تغییر.
4. `ls -ln` روی `route-cache`: مالک `1001:1001`، فایل‌های `.html/.rsc/.meta` و فایل `.tmp` باقی‌نمانده.
5. لاگ: صفر مورد `EROFS`، `Failed to update prerender cache`، `Failed to write image`.
6. Restart و سپس Recreate: ISR به Seed برمی‌گردد؛ Image Cache (Volume) باقی می‌ماند.
7. Image Optimizer + آپلود تصویر بزرگ؛ `docker diff` و `df /tmp`.
8. `docker compose up -d app` واقعی (ترتیب Init) و Rollback با Volume موجود.
9. (اختیاری) پر کردن عمدی `tmpfs` و مشاهده رفتار.

---

## ۱۱. ریسک‌ها و NOT VERIFIED

- Mount `tmpfs` با `read_only` روی مسیر ناموجود، گزینه `uid/gid` و `mode` در Compose نسخه VPS: `NOT TESTED`.
- ISR واقعی (بدنه، بازیابی بعد از Restart) با `flush=true` + `tmpfs`: `NOT TESTED`.
- `/tmp` و sharp/libvips: `NOT VERIFIED`.
- جست‌وجوی نویسنده‌ها فقط در `dist/server` انجام شد؛ `dist/compiled` و وابستگی‌های دیگر `NOT VERIFIED`.
- ریسک پرشدن `tmpfs` و حافظه بدون `mem_limit` Production.
- Hard Link روی `tmpfs`: `INFERRED`.
- ISR فقط برای ۶ مسیر Static؛ اگر در آینده Dynamic Route با `revalidate` اضافه شود، تعداد کلیدها و حجم `tmpfs` رشد می‌کند.
- Staging فعلی (`flush=false`) نماینده Production نیست.

---

## ۱۲. تصمیم‌های لازم از مالک

| # | تصمیم | پیشنهاد پیش‌فرض |
|---|---|---|
| ۱ | معماری ISR: A (tmpfs فقط `route-cache`) / A+`/tmp` / C | **A**، `/tmp` فقط اگر آزمون نشان دهد |
| ۲ | تأیید آزمون Staging بخش ۱۰ | بله |
| ۳ | سقف `size=` برای `tmpfs` | 32 MiB |
| ۴ | پذیرش بازگشت ISR به Seed بعد از Restart | بله |
| ۵ | ساخت Staging با Image `flush=true` | بله |

---

## ۱۳. منابع و فایل‌های بررسی‌شده

`storefront@fb3f354` (فقط خواندن): `package.json`، `next.config.ts`، `docker-compose.prod.yml`، `docker-compose.staging.yml`، `Dockerfile`، `src/app/**` (جست‌وجوی `revalidate`، `fetch`، `use cache`)، خروجی Build محلی (`.next/prerender-manifest.json`، `.next/server`، `.next/standalone`، `required-server-files.json`).

Next 16.4.6: `server/lib/incremental-cache/file-system-cache.js`، `server/lib/incremental-cache/index.js`، `server/lib/route-cache-key.js`، `server/lib/node-fs-methods.js`، `server/next-server.js`، `server/config-shared.js`، `server/config-schema.js`، `server/image-optimizer.js`، `server/app-render/encryption-utils-server.js`، `server/lib/cpu-profile.js`، `build/index.js`.

گزارش‌ها: `Phase-9/F1-Discovery-Report`، `F1-ChatGPT-Runtime-Test-Report`، `F1-Final-Combined-Report`، `F3-Persistent-Image-Cache-Report`، و `Phase-9.5/F1-F3-Compatibility-Discovery`.
