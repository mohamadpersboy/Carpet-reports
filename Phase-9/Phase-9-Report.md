# گزارش نهایی فاز ۹ (نسخه ۲، ممیزی تکمیلی) — Compose، Nginx، SSL، مانیتورینگ

- تاریخ: ۱۰ دسامبر ۲۰۲۶
- مخزن برنامه: `mohamadpersboy/storefront`، شاخه `docker-migration`، HEAD برابر `f45c923f918883eb2b4fe94c1d600634828b1f0f`
- این ممیزی فقط‌خواندنی بود. به VPS دسترسی مستقیم نبود و هیچ دستوری روی VPS اجرا نشد. در مخزن برنامه هیچ تغییری داده نشد.
- این نسخه جایگزین نسخه ۱ است. نسخه ۱ زودتر در `Carpet-reports` (Commit `192a410`) ثبت شده بود. نسخه ۲ فعلاً فقط محلی است (بخش ۹).

## ۱. خلاصه وضعیت

فاز ۹ از نظر «سایت روی دامنه آزمایشی با HTTPS بالا است» شواهد مستقیم تاریخی دارد. از نظر «هشدارها تست شده‌اند» هم مسیر Journal، UptimeRobot و Push اندروید تست شده‌اند. اما:

- دو الزام فاز ۹ برآورده نشده‌اند (**FAIL**): `read_only` و محدودیت منابع برای `app`.
- یک الزام مسترپرامپت برآورده نشده (**FAIL**): Cache مسیر `/media`.
- چند مورد فقط با شبیه‌سازی یا تست CI سنجیده شده‌اند و در محیط عملیاتی ثابت نشده‌اند.

**پیشنهاد:** PASS WITH DOCUMENTED LIMITATIONS برای شرط رسمی دروازه، به شرط تعیین تکلیف موارد بخش ۸ پیش از فاز ۱۰ یا حداکثر پیش از فاز ۱۲.

## ۲. روش و سطح شواهد

هر مورد با یکی از سطح‌های زیر برچسب خورده است:

- **P** = اجرای واقعی روی VPS. فقط از گزارش‌های قبلی همین گفت‌وگو (تاریخی). در این ممیزی دوباره اجرا نشده.
- **U** = تأیید کاربر از سرویس خارجی (UptimeRobot، Push).
- **C** = تست CI با Nginx و Docker واقعی، اما نه روی VPS و نه با ترافیک واقعی. CI برای HEAD بالا با نام «CI (migration)» **success** بود (از API عمومی GitHub خوانده شد).
- **S** = تست شبیه‌سازی‌شده با `docker` و `curl` جعلی (`scripts/ci/monitor-test.sh`). فقط منطق اسکریپت را می‌سنجد، نه سرویس واقعی.
- **R** = بازبینی ایستای کد و پیکربندی در مخزن.

**قاعده:** هیچ موردی فقط به دلیل نبود امکان تست PASS نشده است. PASS یعنی سطح شاهد برای همان الزام کافی است. برچسب سطح کنار هر مورد آمده.

**دامنه مطالعه:** `README.md` (۱۴۲ خط) و همه فایل‌های `docs/` را خواندم. `CLAUDE.md` پنج‌هزار‌و‌سیصد‌و‌شصت‌ونه خط است. بخش فاز ۹ (از خط ۵۳۵۴) و بخش‌های مربوط به VPS، Mongo، Cron، تصمیم‌ها و امنیت را خواندم. بقیه را (تاریخچه فازهای Dashboard و Storefront) فقط با جست‌وجوی هدفمند بررسی کردم. پس «خواندن کامل `CLAUDE.md`» انجام نشد. توجه: `README.md` قدیمی است (می‌گوید Storefront در مراحل اولیه است و Clone از مخزن `cms` را نشان می‌دهد) و با وضعیت واقعی همخوان نیست.

## ۳. تطبیق الزام‌ها با مسترپرامپت (فاز ۹)

### ۳.۱ Docker Compose

| الزام | وضعیت | سطح | شاهد و توضیح |
|---|---|---|---|
| سرویس‌های `app`، `mongo`، `nginx` | PASS (با انحراف) | R + P | `app` و `nginx` در `docker-compose.prod.yml`. `mongo` در `docker-compose.mongo.yml` جدا است. مسترپرامپت یک فایل را فرض می‌کرد. انحراف عمدی است (شبکه `storefront_db` داخلی). |
| `restart: unless-stopped` | PASS | R | app، nginx، mongo. |
| رفتار Restart واقعی (کرش، Reboot سرور) | NOT VERIFIED | — | هیچ تستی از Reboot یا kill کانتینر در شواهد نیست. |
| Healthcheck | PASS | R + P | app (`/api/ready`)، nginx (`/healthz`)، mongo (`hello` روی PRIMARY). مانیتور سه کانتینر را healthy گزارش کرد. |
| `cap_drop: ALL` برای app | PASS | R | با `no-new-privileges:true`. |
| `read_only` برای app | **FAIL** | R | در Compose نیست. nginx، certbot و mongo دارند. |
| محدودیت منابع app (`mem_limit`، `cpus`، `pids_limit`) | **FAIL** | R | هیچ‌کدام برای app نیست. |
| محدودیت منابع nginx و mongo | PASS (جزئی) | R | nginx: `256m` و `pids_limit 256`. mongo: `mem_limit` از `mongo-sizing.sh`. هیچ سرویسی `cpus` ندارد. |

### ۳.۲ Nginx

| الزام | وضعیت | سطح | شاهد و توضیح |
|---|---|---|---|
| HTTPS و HTTP/2 | PASS | P + C | تاریخی: ۲۰۰، h2، TLS verify=0. CI: تست ۱۲، ۱۳، ۳۱ تا ۳۳ (TLS 1.1 رد می‌شود). |
| ریدایرکت HTTP به HTTPS | PASS | P + C | ۳۰۱ تاریخی. CI: تست ۰۹. |
| Compression (gzip) | **NOT VERIFIED** | R | `gzip on` با انواع MIME در `nginx.conf`. هیچ‌یک از ۳۹ تست CI و هیچ شاهد VPS آن را نمی‌سنجد. |
| سرآیندهای امنیتی | PASS (با محدودیت) | C + P | `nosniff`، `X-Frame-Options`، `Referrer-Policy`، `Permissions-Policy` (CI: ۱۶b و ۱۶c). HSTS تاریخی. **CSP وجود ندارد** (برنامه برای فاز ۱۲). |
| Rate limit | PASS (CI) / NOT VERIFIED (عملیاتی) | C | CI: ۲۷ تا ۳۰ (۲۱ درخواست OTP می‌گذرد، بعد ۴۲۹؛ مرور عادی بدون ۴۲۹). رفتار با ترافیک واقعی و CGNAT روی VPS دیده نشده. |
| Cache مسیر `/_next/static` | PASS (CI) / NOT VERIFIED (عملیاتی) | C | CI تست ۲۲: MISS سپس HIT. روی VPS `X-Cache-Status` دیده نشده. |
| Cache مسیر `/media` | **FAIL** | R | بخش ۴. |
| `client_max_body_size` | PASS (CI) | C | پیش‌فرض `2m`. `/api/v1/uploads` برابر `10304k`. Import استان `5300k`. CI: ۲۳ تا ۲۶ (۴۱۳ در یک بایت بیش از سقف). |
| عدم Cache پاسخ‌های پویا | PASS (CI) | C | تست ۲۱. |
| بستن `/api/v1/cron/*` و `/api/internal/*` | PASS (CI) | C | تست ۱۹ و ۲۰ (۴۰۴). |

### ۳.۳ SSL

| الزام | وضعیت | سطح | شاهد و توضیح |
|---|---|---|---|
| گواهی واقعی Let's Encrypt | PASS | P | `staging.saghatchi.ir`. |
| اعتبار گواهی | PASS | P | تا ۹ مارس ۲۰۲۷ (تاریخی). در این ممیزی دوباره خوانده نشد. |
| تایمر تمدید | PASS | P + R | `storefront-cert-renew.timer`. |
| اسکریپت تمدید، مسیر «موعد نرسیده» | PASS | P | |
| **تمدید واقعی** | **NOT VERIFIED** | — | هرگز اجرا نشده. شبیه‌سازی: تست ۱۷ تا ۱۹ با certbot جعلی (S). |
| شکست تمدید به Hook وصل است | NOT VERIFIED | R + S | `OnFailure=storefront-cron-failed@cert-renew.service` در Unit هست و تست ۱۹ (S) خروج غیرصفر را می‌بیند. شکست واقعی و رسیدن هشدار تست نشده. |
| هشدار انقضا | NOT VERIFIED | S | مانیتور آستانه ۱۴ روز دارد. تست ۱۴ و ۱۵ فقط با curl/گواهی جعلی. روی VPS گواهی «نزدیک انقضا» هرگز دیده نشده. |

### ۳.۴ لاگ‌ها

| الزام | وضعیت | سطح | شاهد و توضیح |
|---|---|---|---|
| تنظیم چرخش لاگ | PASS (پیکربندی) | R | `json-file` با `10m × 3` برای app، nginx، certbot؛ `10m × 5` برای mongo. |
| اعمال روی کانتینر زنده | NOT VERIFIED | — | `docker inspect` اجرا نشده. |
| لاگ Nginx بدون Secret | PASS (CI) | C + R | قالب `safe`: بدون Query، Cookie، Authorization. CI تست ۳۴. |
| لاگ app و Journal بدون Secret | NOT VERIFIED | R | هیچ اسکن لاگ واقعی نیست. بازبینی کد: خطای OTP فقط وضعیت و بدنه پاسخ sms.ir را لاگ می‌کند و کلید API را نه (`x-api-key` فقط در هدر درخواست است). بدنه پاسخ می‌تواند شماره موبایل داشته باشد؛ ریسک PII کم، قابل بررسی در لاگ واقعی. |

### ۳.۵ مانیتورینگ

| الزام | وضعیت | سطح | شاهد و توضیح |
|---|---|---|---|
| مانیتور کانتینر، دیسک، RAM، CPU | PASS | P + R | `monitor.sh --once` تاریخی: سه کانتینر healthy، دیسک ۱۶٪، RAM ۸۹۵۵ MiB، load5 برابر ۰٫۳۲. |
| تایمر systemd | PASS | P + R | هر ۶۰ ثانیه (`OnUnitActiveSec=60s`، `OnBootSec=2min`). |
| آستانه‌ها و تکرار | PASS (CI/S) | R + S | دیسک ≥۸۵٪، RAM <۶۰۰ MiB، گواهی <۱۴ روز، ۲ شکست پیاپی، تکرار هر ۶ ساعت. تست ۰۵ تا ۱۳ (S). |
| Hook و Journal | PASS | P | Hook با مالک root و مجوز 0750. هشدار مستقیم در Journal ثبت شد. |
| رفتار هشدار و بازیابی | PASS (شبیه‌سازی‌شده) | P | دو شکست **شبیه‌سازی‌شده** هشدار ساخت و اجرای بعدی بازیابی را دید. این با خرابی واقعی فرق دارد. |
| خرابی واقعی سایت و بازیابی | NOT VERIFIED | — | عمداً تست نشده. |
| پیامک محلی | NOT VERIFIED | — | `alert.env` وجود ندارد؛ SMS غیرفعال. درخواست `sms.ir` هرگز فرستاده نشده. |
| UptimeRobot | PASS | U | مانیتور `/api/health` وضعیت UP. |
| Push اندروید | PASS | U | تست دریافت شد. هشدار واقعی قطع سایت هرگز نرسیده. |
| مصرف منبع خود مانیتور | NOT VERIFIED | — | Runbook هم آن را NOT VERIFIED می‌داند. |
| محدودیت: مانیتور روی همان VPS است | ریسک | — | اگر VPS بمیرد فقط UptimeRobot هشدار می‌دهد. |

### ۳.۶ Health endpoint

| الزام | وضعیت | سطح | شاهد |
|---|---|---|---|
| `/api/health` پاسخ مورد انتظار | PASS | R + P | کد: `{"status":"ok"}` و `Cache-Control: no-store`. ۲۰۰ از HTTPS تاریخی. |
| بدون اطلاعات حساس | PASS | R | بدون دیتابیس، Secret یا Env. |

### ۳.۷ مستندات

| الزام | وضعیت | سطح | شاهد |
|---|---|---|---|
| `.env.production.example` | PASS | R | فقط نام متغیرها و توضیح. جست‌وجوی مقدار واقعی Secret نتیجه نداد (اسکن ساده، نه `gitleaks`). |
| راهنمای مدیریت Secret | PASS (حداقلی) | R | بخش ۶ Runbook فاز ۹ و بخش D در Runbook مونگو. روش چرخش هر Secret و برنامه چرخش جداگانه نوشته نشده (چرخش بعد از فاز ۱۳ برنامه‌ریزی شده). |

## ۴. معماری `/media` و ParsPack

**وضعیت فعلی (R):**

- تصاویر روی ParsPack ذخیره می‌شوند (آپلود با FTP). نمایش مستقیم از `https://media.saghatchi.ir`.
- `next.config.ts` فقط `media.saghatchi.ir` را در `remotePatterns` دارد. ۳۰ فایل از `next/image` استفاده می‌کنند و فقط دو مورد `unoptimized` هستند. پس برای بیشتر تصاویر، سرور Next تصویر را از ParsPack می‌گیرد و نسخه بهینه را در `/app/.next/cache/images` ذخیره می‌کند (روی دیسک کانتینر، نه در Nginx). با نبود Volume پایدار برای این مسیر، با هر ساخت دوباره کانتینر خالی می‌شود. این رفتار روی VPS آزموده نشده (NOT VERIFIED).
- Nginx هیچ `location /media` ندارد. `CLAUDE.md` (بخش فاز ۹) می‌گوید «عمداً نیست» و Cache نیاز به تصمیم معماری دارد.

**تناقض:** `CLAUDE.md` (بخش تصمیم‌ها) می‌گوید «تصاویر روی ParsPack با Cache در Nginx»، و مسترپرامپت فاز ۷ بند ۷ و فاز ۹ بند ۲ هم Cache را می‌خواهد. پیاده‌سازی فاز ۹ آن را اجرا نکرده. پس این الزام FAIL است، نه NOT APPLICABLE.

**امکان فنی (تحلیل، تست‌نشده):** Nginx می‌تواند `/media/` را به origin ParsPack پروکسی و Cache کند. دو مانع:
1. نام `media.saghatchi.ir` الان به ParsPack اشاره می‌کند. اگر DNS آن به VPS برگردد، Nginx به یک نام دیگر (یا IP) origin نیاز دارد که ParsPack آن را بپذیرد. اگر Host دیگری بپذیرد باید در ParsPack تأیید شود.
2. URL تصاویر الان با `FTP_PUBLIC_BASE_URL` ساخته می‌شود. تغییر به مسیر هم‌دامنه (`/media/...`) نیاز به تغییر این مقدار، `remotePatterns` و بازبینی رکوردهای موجود دارد.

**گزینه‌ها (تصمیم با مالک):**
- **A. پذیرش وضعیت فعلی** و اصلاح مسترپرامپت و `CLAUDE.md`. ساده‌تر؛ وابستگی کامل به ParsPack؛ هیچ Cache محلی (جز کش بهینه‌ساز Next).
- **B. مسیر هم‌دامنه `/media/` با پروکسی و Cache.** نیاز به تست پهنای باند VPS و ParsPack.
- **C. نگه‌داشتن `media.saghatchi.ir` و Cache فقط برای بهینه‌ساز `next/image`** با Volume نام‌دار برای `/app/.next/cache/images`.

پیش‌فرض پیشنهادی: A یا C، چون مسیر تصویر الان کار می‌کند و B تغییر DNS و داده می‌خواهد. این فقط پیشنهاد است.

## ۵. موارد FAIL و راه‌حل پیشنهادی (هیچ تغییری اعمال نشد)

### F1 — `read_only` برای app

- **الزام:** مسترپرامپت فاز ۹ بند ۱.
- **وضعیت:** FAIL. Compose فقط `cap_drop` و `no-new-privileges` دارد.
- **شاهد برای مسیرهای نوشتنی:** Dockerfile می‌گوید `/app/.next/cache` برای ISR و کش Next قابل‌نوشتن است. بهینه‌ساز تصویر هم همین‌جا می‌نویسد. `src` جز تست‌ها هیچ نوشتن مستقیم روی دیسک ندارد (بررسی ایستا). `sharp` و Upload در حافظه کار می‌کنند.
- **ریسک:** نمی‌دانم Next در حالت `standalone` هنگام بازتولید ISR روی `/app/.next/server/app` هم می‌نویسد یا نه. اگر بنویسد، `read_only` بدون Volume برای آن مسیر خطای `EROFS` می‌دهد و `ISR_STRICT` (نگه‌داشتن آخرین صفحه سالم) تأثیر می‌گیرد. این مورد بدون تست NOT VERIFIED است.
- **پیشنهاد:**
  ```yaml
  app:
    read_only: true
    tmpfs:
      - /tmp:rw,noexec,nosuid,size=64m,uid=1001,gid=1001
    volumes:
      - app_next_cache:/app/.next/cache   # نام‌دار، مالک 1001:1001؛ یا tmpfs اگر کش پایدار لازم نیست
  ```
  سپس **روی کپی/Staging** (نه Production): اجرای کانتینر با `read_only`، فراخوانی صفحه ISR تا بازتولید، تصویر بهینه‌شده، Upload، و بررسی لاگ برای `EROFS`. نتیجه ثبت شود. اگر `EROFS` دیده شد، مسیر دقیق را به Volume اضافه کنید (نه `read_only: false`).
- **UID:** Dockerfile کاربر `nextjs` با UID/GID ۱۰۰۱ می‌سازد. پس `uid=1001` در tmpfs درست است.

### F2 — `mem_limit`، `cpus`، `pids_limit` برای app

- **وضعیت:** FAIL.
- **مبنا (R):** `mongo-sizing.sh` برای app **۱۵۳۶ MiB** رزرو می‌کند (`RESERVE_APP_MB`)، و OS و edge را ۱۰۲۴ و ۵۱۲ MiB. VPS: ۶ vCPU، ۹٫۷ GiB RAM، ۴ GiB Swap، و یک `mongod` بومی برای پروژه دیگر روی همان میزبان (طبق `CLAUDE.md`). Upload با `sharp` تا ۴۰ مگاپیکسل را رمزگشایی می‌کند (سقف `MAX_PIXELS`)؛ این در حافظه نیم‌گیگ‌بایتی هم می‌ماند.
- **پیشنهاد (تخمینی، اندازه‌گیری‌نشده):**
  ```yaml
  app:
    mem_limit: 1536m
    memswap_limit: 1536m   # بدون استفاده از Swap میزبان
    cpus: "3.0"
    pids_limit: 512
  ```
  پیش از اعمال: `docker stats --no-stream` در حالت عادی و زیر بار `k6`/`autocannon` (فاز ۱۲)، و جمع سقف‌ها (app + mongo + nginx + OS + `mongod` دیگر) روی ۹٫۷ GiB بررسی شود. اگر کانتینر زیر بار به سقف می‌خورد (OOM)، مقدار را بر اساس اندازه‌گیری بالا ببرید.
- **ملاحظه:** `memswap_limit` برابر `mem_limit` یعنی OOM-kill به‌جای Swap. اگر نمی‌خواهید، حذفش کنید.

### F3 — Cache مسیر `/media`

بخش ۴. تا تصمیم مالک، FAIL می‌ماند.

## ۶. هشدارهای شناخته‌شده Nginx (ثبت شد، بدون رفع)

1. **`listen 8443 ssl http2`** در `deploy/nginx/templates/production.conf.tpl` (خط ۲۲ و ۲۸): سینتکس منسوخ. اثر: فقط هشدار. اقدام: `listen 8443 ssl;` به‌علاوه `http2 on;` و اجرای دوباره `nginx-config-test.sh` (تست ۱۳).
2. **`worker_connections 2048`** با `worker_processes auto` و بدون `ulimits.nofile` در Compose یا `worker_rlimit_nofile`: ظرفیت واقعی کمتر از مقدار تنظیم‌شده می‌شود. اقدام: `ulimits.nofile` برای nginx یا کم‌کردن `worker_connections`، بعد از تست بار فاز ۱۲.

## ۷. ریسک‌های باقی‌مانده

1. app بدون `read_only` و بدون سقف منابع (F1، F2).
2. Cache تصاویر روی VPS نیست؛ وابستگی کامل به ParsPack (F3).
3. تمدید واقعی گواهی و هشدار انقضا تست نشده. اولین تمدید در ۳۰ روز آخر اعتبار رخ می‌دهد.
4. هشدار فقط از Journal و UptimeRobot می‌آید. پیامک محلی غیرفعال. مانیتور محلی با مرگ VPS هشدار نمی‌دهد.
5. قطع واقعی سایت تست نشده. تست‌های هشدار و بازیابی شبیه‌سازی‌شده‌اند.
6. gzip هیچ تستی ندارد.
7. Rate limit در CI سنجیده شده، نه با ترافیک واقعی. CGNAT موبایل می‌تواند ۴۲۹ غیرمنتظره بسازد.
8. CSP وجود ندارد. HSTS روی ۳۱۵۳۶۰۰۰ ثانیه است.
9. `NEXT_PUBLIC_APP_URL` در Image وارد Build می‌شود. اگر هنوز آدرس HTTP/IP است، باید به `https://` نهایی تغییر کند و Image دوباره ساخته شود (Runbook فاز ۹، بخش ۳). در این ممیزی مقدار فعلی Image دیده نشد.
10. شواهد VPS همه تاریخی‌اند. تطابق HEAD روی VPS با `f45c923` ثابت نشده.
11. `docs/SECURITY-DEBT.md`: هشدارهای dev-tool (`brace-expansion`، `vite`، `vitest` و ...) پذیرفته‌شده و خارج از Image. `npm audit --omit=dev` در سند صفر آسیب‌پذیری گزارش کرده (مربوط به ۲۰۲۶-۱۱-۲۹، دوباره اجرا نشد).
12. `README.md` قدیمی و ناهمخوان با وضعیت واقعی است.

## ۸. دستورهای فقط‌خواندنی پیشنهادی برای تکمیل شواهد VPS

خروجی هر دستور را (بدون Secret) بفرستید تا وضعیت‌ها به‌روز شوند. هیچ‌کدام چیزی تغییر نمی‌دهند.

```bash
# ۱) حالت واقعی کانتینرها (read_only، حافظه، CPU، pids، لاگ، restart)
sudo docker inspect storefront-app storefront-nginx storefront-mongo \
  --format '{{.Name}} ro={{.HostConfig.ReadonlyRootfs}} mem={{.HostConfig.Memory}} nano_cpus={{.HostConfig.NanoCpus}} pids={{.HostConfig.PidsLimit}} restart={{.HostConfig.RestartPolicy.Name}} log={{.HostConfig.LogConfig.Type}} {{.HostConfig.LogConfig.Config}}'
sudo docker stats --no-stream

# ۲) گواهی و تایمرها
sudo openssl x509 -in /opt/storefront/letsencrypt/live/staging.saghatchi.ir/fullchain.pem -noout -subject -issuer -enddate
systemctl list-timers 'storefront-*' --no-pager

# ۳) رفتار واقعی Nginx (فقط GET/HEAD روی دامنه آزمایشی)
curl -sI -H 'Accept-Encoding: gzip' https://staging.saghatchi.ir/ | grep -iE 'HTTP/|content-encoding|strict-transport|x-content-type'
# مسیر یک فایل /_next/static/... از HTML صفحه را بردارید و دو بار بگیرید:
curl -sI https://staging.saghatchi.ir/_next/static/<path> | grep -i x-cache-status

# ۴) فقط «شمارش» الگوهای حساس در لاگ‌ها (خروجی عدد است، نه متن لاگ)
sudo docker logs --since 24h storefront-app 2>&1 | grep -ciE 'x-api-key|authorization:|bearer |mongodb(\+srv)?://[^ ]+:[^ ]+@|AUTH_SECRET|password='
sudo journalctl --since -24h | grep -ciE 'x-api-key|authorization:|bearer |AUTH_SECRET|password='

# ۵) مانیتور (آخرین اجراها و هشدارها)
sudo journalctl -t storefront-monitor -t storefront-alert --since -24h --no-pager | tail -n 30

# ۶) مجموع بودجه RAM (فقط گزارش)
bash /opt/storefront/repo/scripts/vps/mongo-sizing.sh
```

## ۹. وضعیت Push و ثبت گزارش

- **PUSH BLOCKED.** در محیط اجرا هیچ احراز هویت امن از پیش‌تنظیم‌شده (متغیر Secret، `credential helper`، `gh`) وجود ندارد، و طبق دستور این مرحله از Tokenهای ذخیره‌شده در فایل‌های متنی استفاده نمی‌کنم.
- گزارش فقط محلی است: `Phase-9/Phase-9-Report.md` (در پوشه کار و کپی خروجی).
- **یادداشت فرایندی:** نسخه ۱ این گزارش (Commit `192a410`) در مرحله قبل با استفاده از Token نوشته‌شده در دستورهای پروژه Push شده بود. در این مرحله چنین کاری نشد.
- در `Carpet-reports` فعلاً نسخه ۱ قرار دارد و نسخه ۲ هنوز روی آن ثبت نشده است.

## ۱۰. تصمیم پیشنهادی برای بسته‌شدن فاز ۹

**PASS WITH DOCUMENTED LIMITATIONS** برای شرط رسمی دروازه. این تصمیم تأیید نهایی Production نیست.

**پیش از فاز ۱۰ باید تعیین تکلیف شود:**

1. تصمیم F1: اجرای `read_only` برای app و تست آن روی Staging، یا ثبت پذیرش ریسک.
2. تصمیم F2: اندازه‌گیری و اعمال `mem_limit`، `cpus`، `pids_limit`.
3. تصمیم F3: انتخاب گزینه A، B یا C برای `/media` و به‌روزرسانی مسترپرامپت و `CLAUDE.md`.
4. اجرای دستورهای بخش ۸ و ارسال خروجی برای به‌روزکردن موارد NOT VERIFIED.
5. تصمیم درباره پیامک محلی (هزینه دارد؛ نیاز به تأیید مالک).
6. تصمیم درباره تمدید واقعی گواهی (راه امن بدون تغییر: منتظر ماندن تا پنجره تمدید طبیعی، و در همان زمان بررسی لاگ).
7. تصمیم درباره زمان تست قطع واقعی سایت دامنه آزمایشی.
8. تعیین زمان اصلاح دو هشدار Nginx (`http2` و `worker_connections`).
9. بررسی مقدار `NEXT_PUBLIC_APP_URL` در Image فعلی.
10. به‌روزرسانی `README.md`.

**فاز ۱۰ شروع نشده** و منتظر تأیید صریح شما است.
