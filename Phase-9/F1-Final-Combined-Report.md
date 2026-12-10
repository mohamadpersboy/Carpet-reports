# F1 — گزارش نهایی یکپارچه (Claude + تست‌های VPS با راهنمایی ChatGPT)

> **بازنگری (۱۰ دسامبر ۲۰۲۶):** نسخه‌ی قبلی این گزارش نوشته بود نتیجه‌ی CI برای Commit `05c54e6` (از جمله Job `mongo-compose`) دیده نشده است. این ادعا اصلاح شد. مالک Run را بررسی کرد و من هم صفحه‌ی Summary همان Run را مستقیم باز کردم و با گفته‌ی او تطبیق دادم. جزئیات در بخش A.۴ است. فقط وضعیت CI برای `05c54e6` عوض شد. وضعیت CI برای Commitهای دیگر و همه‌ی شواهد VPS بدون تغییر ماند.

تاریخ: ۱۰ دسامبر ۲۰۲۶ — Repository برنامه: `mohamadpersboy/storefront`، شاخه `docker-migration`.

**وضعیت F1: PARTIAL (جزئی).** مسیر اصلی «اجرای واقعی اپ با فایل‌سیستم فقط‌خواندنی + `isrFlushToDisk=false` + MongoDB مستقل» روی VPS برای صفحه اصلی پیش رفته و سالم گزارش شده است. اما چند تست از برنامه ده‌گانه‌ی F1 اجرا یا گزارش نشده‌اند (بخش ۴). تصمیم بستن F1 با مالک پروژه است. F2، F3 و فاز ۱۰ شروع نشده‌اند.

## خلاصه‌ی سه‌دسته‌ای

| دسته | چه چیزی | منبع | توضیح |
|---|---|---|---|
| **تست‌های CI** (GitHub Actions، Runner مجازی، Docker و Mongo واقعی روی Runner) | Run `48506574285` برای `05c54e6`: پنج Job همگی موفق | مالک + بازبینی Summary توسط Claude | **VPS نیست.** لینک: https://github.com/mohamadpersboy/storefront/actions/runs/48506574285 |
| **Runtime روی VPS** (Staging واقعی) | `read_only`، `isrFlushToDisk=false`، Mongo `rs0`، Restart اپ، قطع و وصل Mongo برای صفحه‌ی اصلی | مالک (ChatGPT-guided) | شواهد در `F1-ChatGPT-Runtime-Test-Report.md`. **جایگزین CI نیست و CI جایگزین آن نیست.** |
| **NOT TESTED / NOT VERIFIED** | تست‌های باقی‌مانده | — | بخش ۷؛ هیچ‌کدام با موفقیت CI بسته نشده‌اند. |

## ۰. نقشه گزارش‌ها در `Phase-9/`

| فایل | منبع | وضعیت در این نسخه |
|---|---|---|
| `Phase-9-Implementation-Report.md` | Claude (نشست قبلی، پیاده‌سازی فاز ۹) | حفظ شد. بخشی از وضعیت آن قدیمی است (بخش ۶). |
| `Phase-9-Report.md` (v2) | Claude (ممیزی فقط‌خواندنی) | حفظ شد. |
| `Phase-9-Report-v3.md` | Claude + خروجی‌های VPS که مالک اجرا کرد | حفظ شد. |
| `F1-Discovery-Report.md` | Claude (ایستا + شواهد `docker diff` مالک) | حفظ شد. |
| `F1-ChatGPT-Runtime-Test-Report.md` | مالک (ChatGPT-guided)، مستندشده توسط Claude | جدید. |
| `F1-Final-Combined-Report.md` | این فایل | جدید. |

هیچ گزارش قبلی حذف یا بازنویسی نشده است. نتایج CI و تست VPS در دو بخش جدا آمده‌اند و با هم مخلوط نشده‌اند.

---

# بخش A — Claude: پیاده‌سازی، تست‌های CI و Workflow

**منبع همه‌ی موارد این بخش:** بازبینی کد، تست‌های محلی Claude در Sandbox (Node 22، بدون Docker)، و وضعیت CI در حدی که دیده شد. **هیچ‌چیز این بخش تست VPS نیست.**

## A.۱ Commitها (`docker-migration`، `main` دست‌نخورده روی `10ff0f6`)

| Commit | محتوا |
|---|---|
| `f45c923` | مبنای فاز ۹ (ایمن‌سازی `edge.env` در `monitor.sh`). |
| `b5ba019` | F1: Build Arg `ISR_FLUSH_TO_DISK` (فقط Image Staging)، `docker-compose.staging.yml`، `scripts/staging/staging-setup.sh`، `.github/workflows/staging-image.yml`، `scripts/ci/readonly-smoke.sh`، Runbook، بخش `CLAUDE.md`، ۴ تست. |
| `05c54e6` | اصلاح `tryAuth()` در `docker/mongo/bootstrap.js` (`|| true` حذف شد) + ۱۱ تست Regression. |

## A.۲ تغییرات کد

- `next.config.ts`: فقط با `ISR_FLUSH_TO_DISK=0` در زمان Build کلید `experimental.isrFlushToDisk=false` اضافه می‌شود. بدون آن هیچ کلیدی اضافه نمی‌شود. `Dockerfile` یک `ARG` بدون مقدار پیش‌فرض دارد، پس Image Production بدون تغییر می‌ماند.
- Staging مستقل: پروژه `storefront-staging`، کانتینرهای `staging-app` و `staging-mongo`، شبکه‌های `staging_default` و `staging_db` (internal)، Volumeهای جدا، Mongo بدون پورت منتشرشده، `127.0.0.1:3100`، `read_only` و `tmpfs /tmp` برای app. سقف‌های `1g`، `1.5 CPU` و `512 PID` فقط محافظ Production هستند و مقدار F2 نیستند.
- `staging-setup.sh`: Secretهای تازه و تصادفی، فهرست سفید کلیدهای سرویس خارجی از Production (فقط خواندن)، Assert برای اینکه URI و `AUTH_SECRET` با Production یکی نباشد.
- `bootstrap.js`: `tryAuth()` فقط `1` یا `{ ok: 1 }` را موفق می‌داند.

## A.۳ تست‌های محلی Claude (Sandbox، Node 22 — نه 24)

| بررسی | نتیجه |
|---|---|
| ESLint | بدون خطا (روی `b5ba019` و `05c54e6`) |
| Typecheck | بدون خطا |
| Vitest روی `b5ba019` | 1154 موفق، 3 Skip، 0 ناموفق (شامل ۴ تست جدید `isr-flush-config`) |
| Vitest روی `05c54e6` (محلی Claude) | 1165 موفق، 3 Skip، 0 ناموفق (شامل ۱۱ تست جدید `mongo-bootstrap-auth`). همین عدد در Job `quality` در CI هم ثبت شده (بخش A.۴). |
| `next build` بدون Arg | موفق؛ `required-server-files.json`: `isrFlushToDisk = true`؛ `.next/server/app` حدود ۲۰ MB |
| `next build` با `ISR_FLUSH_TO_DISK=0` | موفق؛ `isrFlushToDisk = false`؛ در مقایسه‌ی دو Config فقط همین کلید فرق داشت |
| `staging-setup.sh` | روی پوشه‌ی ساختگی (بدون Secret واقعی) شامل حالت‌های منفی و اجرای دوباره، موفق |
| Regression تست `tryAuth` روی کد **قدیمی** | ۴ تست رد (۴، ۵، ۹، ۱۰) و ۷ تست قبول؛ روی کد اصلاح‌شده هر ۱۱ قبول |

**تست‌های Skip:** ۳ تست Skip در Vitest مربوط به `get-or-create-cart.integration.test.ts` هستند. در CI همین سه تست در Job `integration` به‌صورت `cart-integration` اجرا و موفق شده‌اند (۳ از ۳).

## A.۴ وضعیت GitHub Actions

### نتیجه‌ی مستند: Run `48506574285` برای Commit `05c54e6` (فقط همین Commit)

- لینک: https://github.com/mohamadpersboy/storefront/actions/runs/48506574285
- Workflow «CI (migration)» (`ci.yml`)، Run شماره ۴۳، Trigger: push روی `docker-migration`، ۱۰ دسامبر ۲۰۲۶. **وضعیت کلی: Success**، مدت ۱۳ دقیقه و ۲۷ ثانیه.
- **منبع و میزان بازبینی:** مالک نتیجه‌ی Run را اعلام کرد. من صفحه‌ی Summary همین Run را (بدون ورود به حساب) باز کردم و فهرست Jobها، وضعیت کلی، مدت‌ها و Annotationها را با گفته‌ی او تطبیق دادم. **لاگ مرحله‌به‌مرحله‌ی هر Job را ندیدم** (برای کاربر وارد‌نشده بسته است). پس نتیجه‌ی هر Job از وضعیت کلی Success (یک Run فقط وقتی Success است که همه‌ی Jobها موفق باشند) و Annotationها و گفته‌ی مالک آمده است.

| Job | نتیجه | مدت | آنچه در Summary قابل‌مشاهده است |
|---|---|---|---|
| `quality` | SUCCESS | 3m 8s | تست Unit: ۱۳۶ فایل، ۱۱۶۸ تست، ۱۱۶۵ موفق، ۰ ناموفق، ۳ Skip. (با شمارش محلی Claude روی همان Commit یکی است.) |
| `integration` | SUCCESS | 1m 36s | Integration: ۹ فایل، ۵۲ تست، همه موفق. `cart-integration`: ۳ تست، همه موفق. تست‌های Integration با MongoDB واقعی روی Runner (طبق گفته‌ی مالک، Replica Set تک‌نود). |
| `edge` | SUCCESS | 43s | فقط یک هشدار منسوخ‌شدن Node 20 برای یک Action دیده می‌شود. شمارش تست در Annotation نیست. |
| `mongo-compose` | SUCCESS | 4m 29s | مرحله‌ی End-to-End Compose: خلاصه‌ی Annotation با `RESULT: ALL CHECKS PASSED` (Hardening: بدون پورت منتشرشده، شبکه‌ی internal، uid 999، `cap_drop`، `read_only`، Auth، KeyFile، `rs0` با PRIMARY، دسترسی ناشناس رد می‌شود) و Persistence (Restart، Stop/Start، SIGKILL، ساخت دوباره‌ی کانتینر). تمرین Dump/Restore: ۴۳ کالکشن و ۱۰۷۸ سند `IDENTICAL`، تست منفی خرابی را تشخیص داد، `REHEARSAL RESULT: SUCCESS`. |
| `image` | SUCCESS | 10m 11s | در Annotationها: E2E (`passed=1 failed=0`؛ OTP، سبد، Checkout، پرداخت آنلاین، حساب و سفارش‌ها)، Load (صفحه‌ی اصلی ISR: ۲۵۱۶ req/s، p99=9ms، بدون non-2xx؛ API سبد: ۶۵۵ req/s، p99=26ms، بدون خطا)، `isr`: `B samples: strict_empty=0/20 control_v1=6/20`، اندازه‌ی Image ۱۱۳ MB، Publish به `ghcr.io/mohamadpersboy/storefront:05c54e6…`. گام‌های اسکن Image و Runtime Smoke طبق گفته‌ی مالک گذرانده شده‌اند؛ لاگ آن‌ها را ندیدم. |

**Annotationهای غیرمسدودکننده:** ۳ تست Skip (`get-or-create-cart.integration.test.ts`) که در Job `integration` به‌صورت `cart-integration` اجرا و موفق شده‌اند؛ چهار هشدار Lint داکر درباره‌ی `ENV` در `Dockerfile` خط ۳۶ (`SecretsUsedInArgOrEnv` برای `SMS_IR_API_KEY`، `FTP_PASSWORD`، `OTP_HASH_SECRET`، `AUTH_SECRET`)؛ یک هشدار Node 20. اینکه این `ENV`ها فقط مقدارهای ساختگیِ Build هستند طبق خواندن قبلی Dockerfile است و در این بازبینی دوباره راستی‌آزمایی نشد.

### مرز این نتیجه

- **فقط** برای Commit `05c54e6` و Run بالاست. به `b5ba019` یا Workflow دیگر (مثلاً `staging-image.yml`) تعمیم داده نشده.
- این Run روی Runner گیت‌هاب اجرا شده است، **نه روی VPS**. Job `mongo-compose` یک Mongo جدا روی Runner است. Image منتشرشده‌ی `05c54e6` (Tag کامل SHA) در شواهد VPS ما اجرا نشده؛ Staging از Image `staging-isr0-b5ba019…` استفاده کرد.
- در Annotationهای دیده‌شده تصریح نشده که اجرای **دوباره‌ی** `bootstrap.js` (Idempotency) در CI تست شده است. پس این مورد از این Run نتیجه نمی‌گیرد و روی VPS هم NOT VERIFIED می‌ماند.

### وضعیت CI برای بقیه‌ی Commitها و Workflowها

| مورد | وضعیت | منبع و توضیح |
|---|---|---|
| `ci.yml` روی `f45c923` | موفق | `Phase-9-Implementation-Report.md` و بررسی عمومی API در نشست‌های قبلی |
| `ci.yml` روی `b5ba019` | **NOT VERIFIED** | شاهدی دیده نشد و به آن تعمیم نمی‌دهم |
| `staging-image.yml` روی `b5ba019` | **استنباط، نه مشاهده** (بدون تغییر) | Image `staging-isr0-b5ba019…` روی GHCR وجود دارد و روی VPS اجرا شده (گزارش مالک). طبق تعریف Workflow، Push آخرین مرحله است و بعد از Assert، Trivy، `runtime-smoke.sh` و `readonly-smoke.sh` می‌آید. برای قطعیت باید تب Actions همان Run دیده شود. |

## A.۵ آنچه Claude اجرا نکرد

- هیچ دستوری روی VPS.
- Docker (در Sandbox نبود): Image Staging را خودم نساختم و `readonly-smoke.sh` را محلی اجرا نکردم.
- Node 24 (فقط Node 22).

---

# بخش B — تست‌های واقعی VPS با راهنمایی ChatGPT

**منبع:** مالک، ۲۰۲۶-۱۲-۱۰. Claude خروجی خام را ندیده؛ متن کامل و جزئیات در `F1-ChatGPT-Runtime-Test-Report.md` است. اینجا فقط خلاصه برای مقایسه آمده.

- Commit کد روی VPS: `05c54e6`. Image: `…/storefront:staging-isr0-b5ba019…`. Staging در `/opt/storefront-staging`، پورت `127.0.0.1:3100`.
- Inspect اپ: `running | healthy | ReadOnly=true | Memory=1073741824 | NanoCPUs=1500000000 | PidsLimit=512`. `isrFlushToDisk = false` داخل Image.
- Mongo: `rs0`، `PRIMARY`، Auth فعال، کاربرهای `stg_root`/`stg_app`/`stg_backup`، دیتابیس `carpet_staging`، Mongo هم `read_only: true`. اتصال واقعی Mongoose با `stg_app`: `Mongo ping: OK`.
- HTTP: 200، حدود `0.051s`. پنج درخواست: `STALE → HIT → HIT → HIT → HIT`. بعد از Restart اپ: `STALE → HIT → HIT`.
- قطع Mongo: مرجع قبل از قطع `200/STALE`؛ سه درخواست حین قطع: `200/HIT` ×۳ با `x-nextjs-prerender: 1`.
- بازیابی: Mongo دوباره `healthy`، `Mongo ping: OK`، هر دو کانتینر در پایان `running/healthy`.

| تست | نتیجه (گزارش مالک) |
|---|---|
| ۱۳ مورد اول جدول (Isolation تا App reconnect) | PASS |
| Dynamic DB-dependent pages during outage | NOT TESTED |
| Fresh ISR regeneration while Mongo is unavailable | NOT VERIFIED |

---

## ۴. تطبیق با برنامه‌ی ده‌گانه‌ی Runtime Test در F1

| # | تست برنامه‌ریزی‌شده | وضعیت | توضیح |
|---|---|---|---|
| ۱ | اجرای اپ با فایل‌سیستم Read-only | PASS (گزارش‌شده) | `ReadOnly=true` + Healthy + HTTP 200. `tmpfs /tmp` و `docker diff` گزارش نشده. |
| ۲ | بازسازی صفحه ISR و بررسی کش | PARTIAL | هدرهای `STALE/HIT` دیده شد. صحت **محتوای** بازسازی‌شده بررسی نشد. |
| ۳ | بهینه‌سازی تصویر و رفتار کش | NOT TESTED | در گزارش نیست. |
| ۴ | بررسی لاگ برای `EROFS` و خطای نوشتن | NOT VERIFIED | در گزارش نیست. |
| ۵ | Restart کانتینر و رفتار ISR | PASS (فقط هدر و سلامت) | محتوای بعد از Restart بررسی نشد. |
| ۶ | قطع Mongo و `ISR_STRICT` | PARTIAL | فقط صفحه Cacheشده؛ `ISR_STRICT` عملاً آزمون نشده (بخش ۵). |
| ۷ | آپلود و خواندن تصویر از FTP Staging | NOT TESTED | در گزارش نیست. |
| ۸ | OTP واقعی | NOT TESTED | در گزارش نیست. |
| ۹ | سفارش آزمایشی و پرداخت Sandbox | NOT TESTED | در گزارش نیست. |
| ۱۰ | Healthcheck و عدم تأثیر بر Production | Healthcheck: PASS؛ Production: NOT VERIFIED | شواهدی از دست‌نخورده‌ماندن Production (مثلاً Inspect کانتینرهای `storefront-*`) در گزارش نیست. |

## ۵. تحلیل Claude (نه نتیجه‌ی تست)

این بخش استنباط من از متن گزارش مالک است و بدون زمان‌بندی و بدنه‌ی پاسخ‌ها قطعی نیست.

1. **آزمون قطع Mongo احتمالاً `ISR_STRICT` را نیازموده است.** صفحه اصلی `revalidate = 60` دارد. درخواست مرجع قبل از قطع `STALE` بود، یعنی بازتولید پس‌زمینه شروع شد. سه `HIT` بعدی احتمالاً داخل همان پنجره‌ی ۶۰ ثانیه‌ای بوده‌اند. `ISR_STRICT` وقتی مهم می‌شود که Next بعد از انقضای پنجره، هنگام قطع DB، بازتولید کند. مدت قطع در گزارش نیست.
2. **هدرها صحت محتوا را ثابت نمی‌کنند.** Image با Mongo ساختگی Build شده و صفحات Build-time داده‌ی خالی دارند. فقط وضعیت و هدر بررسی شده، نه بدنه. با `isrFlushToDisk=false` کش فقط در حافظه است. پس بعد از Restart نخستین پاسخ `STALE` از نسخه‌ی Build-time می‌آید. اینکه محتوای درست در Staging بازتولید می‌شود ثابت نشده. این همان ریسک ثبت‌شده در `F1-Discovery-Report.md` است و همچنان باز است.
3. **`read_only` فقط برای مسیر اجراشده تأیید شده.** بدون `docker diff` و بدون جست‌وجوی لاگ برای `EROFS` / `Failed to write`، نبود نوشتن ناموفق ثابت نشده. مسیرهای Upload و Image Optimizer اجرا نشده‌اند.
4. **ترتیب Bootstrap و `git pull` معلوم نیست.** VPS روی `05c54e6` است ولی Image از `b5ba019` ساخته شده. `bootstrap.js` از مخزن روی VPS خوانده می‌شود، نه از Image. اگر Bootstrap بعد از Pull اجرا شده باشد، نسخه‌ی اصلاح‌شده روی mongosh واقعی اولین اجرای موفق خود را دیده است. اجرای دوباره (Idempotency) در گزارش نیست. (CI برای `05c54e6` اجرای Bootstrap را روی mongosh واقعی روی Runner گذرانده؛ آن شاهد CI است، نه VPS.)

## ۶. تناقض‌ها و موارد قدیمی (چیزی بی‌صدا حذف نشده)

| گزارش قبلی | چه گفته | وضعیت نهایی و دلیل |
|---|---|---|
| `F1-Discovery-Report.md` (نسخه اول) | مسیر نوشتن ISR را `/app/.next/server/app` ثبت کرده بود | **اصلاح شد** در همان فایل (بخش ۱۱): مسیر واقعی `/app/.next/server/route-cache` است. دلیل: `docker diff` از کانتینر Production. |
| نسخه‌ی قبلی همین گزارش | «نتیجه‌ی CI برای `05c54e6` و Job `mongo-compose` دیده نشده (NOT VERIFIED)» | **اصلاح شد.** Run `48506574285` (https://github.com/mohamadpersboy/storefront/actions/runs/48506574285) با پنج Job موفق مستند شد (A.۴). دلیل ادعای قبلی: Rate-limit API در Sandbox؛ نه ناموفق‌بودن CI. |
| `Phase-9-Implementation-Report.md` | «Status: PARTIAL (nothing run on the VPS)» و `HSTS_MAX_AGE=0` | **قدیمی.** بعداً روی VPS گواهی واقعی صادر و HSTS مرحله‌ای تا ۳۱۵۳۶۰۰۰ بالا رفت (`Phase-9-Report-v3.md`). فایل اصل حفظ شده. |
| `Phase-9-Report.md` (v2) | «۳۹ تست CI برای Nginx» | **شمارش من ناقص بود.** Implementation Report می‌گوید nginx runtime ‏۴۴/۴۴. دوباره شمردم: ۳۷ خط `t "…"` که ظاهراً بخشی از Assertهای دیگر را نمی‌گیرد. عدد مرجع ۴۴/۴۴ است (خروجی Runner، توسط من دوباره اجرا نشد). |
| v2 و v3 | تطابق HEAD در VPS با `f45c923`: NOT VERIFIED | **به‌روز شد:** مالک می‌گوید کد روی VPS `05c54e6` است. این فقط مخزن کد روی VPS را نشان می‌دهد، نه Tag کانتینرهای Production. |
| v2 (F2) | پیشنهاد `mem_limit 1536m`، `cpus 3.0`، `pids 512` برای app | **دست‌نخورده.** Staging سقف‌های متفاوت و فقط محافظتی دارد (`1g`، `1.5`، `512`) که مقدار F2 نیستند. app Production طبق v3 هنوز بدون سقف است (در این F1 دوباره بررسی نشد). |
| `F1-Discovery-Report.md` §۱۰ | برنامه‌ی تست Staging | بخشی اجرا شد (بخش ۴ همین گزارش). |
| `F1-Discovery-Report.md` | `tmpfs /tmp` بخشی از طرح | در گزارش VPS مستقیم تأیید نشده (NOT VERIFIED). |

## ۷. فهرست جامع NOT TESTED / NOT VERIFIED

**NOT TESTED:** Image Optimizer، آپلود FTP Staging، OTP واقعی، سفارش و پرداخت Sandbox، صفحات و APIهای وابسته به Query تازه MongoDB هنگام قطع.

**نکته:** موفقیت CI (A.۴) هیچ‌کدام از موارد زیر را نمی‌بندد؛ آن‌ها Runtime روی VPS هستند.

**NOT VERIFIED:** بازتولید ISR هنگام قطع DB، `ISR_STRICT`، صحت محتوای صفحه بعد از Restart، نبود `EROFS` و خطای نوشتن در لاگ، `docker diff` و `tmpfs /tmp`، رفتار sharp/libvips در `/tmp`، دست‌نخورده‌بودن Production (شاهدی ارائه نشده)، Idempotency اجرای دوباره‌ی Bootstrap، ترتیب Pull و Bootstrap، نتیجه‌ی `ci.yml` روی `b5ba019`، نتیجه‌ی `staging-image.yml` (فقط استنباط).

**ثابت‌شده نیست و در کنار آن باز است:** F2 (سقف منابع Production)، F3 (کش `/media`)، پیامک محلی و قطع واقعی سایت (از گزارش‌های قبلی).

## ۸. منبع‌ها و امنیت

- نتایج Claude (CI، تست محلی، کد) و نتایج VPS (مالک) جدا نگه داشته شده‌اند. هیچ نتیجه‌ی CI به‌عنوان تست VPS معرفی نشده و برعکس.
- در این گزارش‌ها Secret، رمز، Token یا مقدار محرمانه‌ای نیست. نام کاربرهای Mongo (`stg_*`) و مسیرها فقط شناسه هستند.
- این کار فقط مستندسازی بود: به مخزن `storefront` و VPS دست نخورد.

## ۹. وضعیت F1 و Phase 9، قدم بعد

- **F1 همچنان PARTIAL است.** دلیل: چند تست ده‌گانه‌ی Runtime روی VPS اجرا یا گزارش نشده‌اند (بخش ۴ و ۷)، و موفقیت CI آن‌ها را جایگزین نمی‌کند. فقط اگر همه‌ی موارد دروازه‌ی خروج F1 با شواهد واقعی پوشش داده شوند، تغییر وضعیت پیشنهاد می‌شود. تغییر وضعیت با مالک است.
- **تکمیل F1 به معنی تکمیل Phase 9 نیست.** Phase 9 در مسترپرامپت شامل Compose، Nginx، SSL و Monitoring در محیط Production است؛ F1 فقط یکی از موارد باز آن است (همراه F2 و F3 و مواردی که در `Phase-9-Report-v3.md` آمده).
- F2، F3 و Phase 10 مجوز شروع ندارند و بدون تأیید صریح مالک شروع نمی‌شوند.
