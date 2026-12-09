# گزارش ممیزی نهایی فاز ۹ — Compose، Nginx، SSL، مانیتورینگ

- تاریخ ممیزی: ۱۰ دسامبر ۲۰۲۶
- مخزن برنامه: `mohamadpersboy/storefront` — شاخه `docker-migration`
- HEAD بررسی‌شده: `f45c923f918883eb2b4fe94c1d600634828b1f0f`
- نوع ممیزی: فقط‌خواندنی. هیچ کدی تغییر نکرد. به VPS دسترسی مستقیم نبود. هیچ دستوری روی VPS اجرا نشد.

## ۱. دامنه و روش

- Clone فقط‌خواندنی شاخه `docker-migration` و بررسی فایل‌های فاز ۹: `docker-compose.prod.yml`، `docker-compose.mongo.yml`، `deploy/nginx/*`، `deploy/systemd/*`، `scripts/vps/monitor.sh`، `deploy/alert-hook.example.sh`، `src/app/api/health/route.ts`، `.env.production.example`، `docs/PHASE9-EDGE-RUNBOOK.md`.
- `CLAUDE.md` (۵۳۶۹ خط) و `README.md` را کامل نخواندم. فقط با جست‌وجوی هدفمند بخش‌های مربوط را بررسی کردم. بخش فاز ۹ در `CLAUDE.md` (از خط ۵۳۵۴) را خط‌به‌خط ندیدم.
- شواهد VPS (شماره‌های ۱ تا ۱۲ در بخش ۲) همه از گزارش‌های قبلی همین گفت‌وگو هستند. این ممیزی آن‌ها را دوباره اجرا نکرده است.

### انواع شواهد

- **H** = شواهد تاریخی از همین گفت‌وگو (اجرا روی VPS در گذشته).
- **R** = شواهد تازه از بررسی مخزن در این ممیزی.
- **V** = اجرای تازه روی VPS. در این ممیزی هیچ مورد V وجود ندارد.
- **U** = تأیید کاربر درباره سرویس خارجی.

## ۲. شواهد تاریخی (H و U)

1. گواهی Let's Encrypt واقعی برای `staging.saghatchi.ir` تا ۹ مارس ۲۰۲۷. (H)
2. HTTPS با کد ۲۰۰، HTTP/2، نتیجه تأیید TLS برابر ۰. (H)
3. HTTP با کد ۳۰۱ به HTTPS هدایت می‌شود. (H)
4. HSTS مرحله‌ای تا ۳۱۵۳۶۰۰۰ ثانیه بالا رفت. بدون `includeSubDomains` و `preload`. (H)
5. تایمر تمدید نصب شد. اسکریپت دستی گزارش داد «زمان تمدید نرسیده». تمدید واقعی تست نشده. (H)
6. تایمر مانیتورینگ نصب شد. `monitor.sh --once`: سه کانتینر سالم، `health` و `ready` برابر ۲۰۰، گواهی معتبر، دیسک ۱۶٪، RAM آزاد ۸۹۵۵ MiB، load5 برابر ۰٫۳۲ روی ۶ هسته. (H)
7. Hook هشدار در `/opt/storefront/alert-hook.sh`، مالک root، مجوز 0750. (H)
8. فایل `alert.env` وجود نداشت، پس پیامک محلی پیکربندی نشده. (H)
9. هشدار مصنوعی مستقیم در Journal ثبت شد. (H)
10. دو شکست شبیه‌سازی‌شده پشت‌سرهم، هشدار برای app، MongoDB و Nginx ساخت. (H)
11. اجرای بعدی مانیتور بازیابی را دید و برای هر سه کانتینر پیام بازیابی ساخت. (H)
12. مانیتور UptimeRobot برای `https://staging.saghatchi.ir/api/health` ساخته شد و UP بود. مخاطب هشدار تنظیم شد. اعلان Push اندروید دریافت شد. (U)
13. قطع و وصل واقعی سایت عمداً تست نشده. DNS اصلی و `www` تا فاز ۱۴ دست‌نخورده می‌ماند.

## ۳. جدول وضعیت الزام‌ها

| # | الزام | وضعیت | نوع شاهد | توضیح |
|---|---|---|---|---|
| 1.1 | سرویس‌های app، mongo، nginx | VERIFIED با انحراف | R + H | `app` و `nginx` در `docker-compose.prod.yml` هستند. `mongo` در فایل جدا `docker-compose.mongo.yml` است، نه در Compose تولید. سه کانتینر در مانیتور سالم گزارش شدند. |
| 1.2 | سیاست restart | VERIFIED | R | `unless-stopped` برای app، nginx و mongo. |
| 1.3 | Healthcheck | VERIFIED | R + H | برای هر سه تعریف شده. سلامت اجرا از مانیتور تاریخی آمده. |
| 1.4 | محدودیت منابع | **FAILED** (جزئی) | R | nginx: `mem_limit 256m` و `pids_limit 256`. mongo: `mem_limit` پویا. **app: هیچ `mem_limit`، `cpus` یا `pids_limit` ندارد.** هیچ سرویسی `cpus` ندارد. |
| 1.5 | `read_only` برای app | **FAILED** | R | در `docker-compose.prod.yml` برای `app` وجود ندارد. برای nginx، certbot و mongo هست. |
| 1.6 | `cap_drop` برای app | VERIFIED | R | `cap_drop: [ALL]` و `no-new-privileges:true`. |
| 2.1 | HTTPS و HTTP/2 | VERIFIED | H + R | |
| 2.2 | فشرده‌سازی | VERIFIED (پیکربندی) | R | `gzip` با سطح ۵. رفتار واقعی `Content-Encoding` روی VPS اجرا نشده: NOT VERIFIED. |
| 2.3 | سرآیندهای امنیتی | VERIFIED با محدودیت | R + H | `nosniff`، `X-Frame-Options`، `Referrer-Policy`، `Permissions-Policy` و HSTS. **CSP ندارد** (برای فاز ۱۲ برنامه‌ریزی شده). |
| 2.4 | Rate limit | VERIFIED (پیکربندی) / NOT VERIFIED (رفتار) | R | چند Zone تعریف شده: OTP، auth، آپلود، عمومی، `limit_conn`. پاسخ ۴۲۹ روی VPS تست نشده. |
| 2.5 | Cache برای `/_next/static` | VERIFIED (پیکربندی) / NOT VERIFIED (HIT) | R | `proxy_cache` با ۷ روز. وجود `X-Cache-Status: HIT` روی VPS ندیده شده. |
| 2.6 | Cache برای `/media` | NOT APPLICABLE | R | عمداً `location /media` ندارد. تصاویر از `media.saghatchi.ir` مستقیم از ParsPack سرو می‌شوند. این با متن اولیه مسترپرامپت (Proxy و Cache دیسکی) متفاوت است. باید تصمیم معماری ثبت شود. |
| 2.7 | `client_max_body_size` | VERIFIED (پیکربندی) / NOT VERIFIED (۴۱۳) | R | پیش‌فرض `2m`، آپلود `10304k`، مسیر دیگر `5300k`. رفتار ۴۱۳ تست نشده. |
| 3.1 | گواهی Let's Encrypt واقعی | VERIFIED | H | |
| 3.2 | اعتبار گواهی | VERIFIED | H | تا ۹ مارس ۲۰۲۷. تاریخ را در این ممیزی دوباره نخواندم. |
| 3.3 | تایمر تمدید | VERIFIED | H + R | |
| 3.4 | اسکریپت تمدید | VERIFIED (اجرای «موعد نرسیده») | H | **تمدید واقعی NOT VERIFIED.** |
| 3.5 | مکانیزم هشدار انقضا | NOT VERIFIED | R + H | مانیتور آستانه ۱۴ روز دارد و نوع `cert-renew-failed` در Hook هست. هیچ‌کدام در شکست واقعی یا نزدیک انقضا آزمایش نشده. |
| 4.1 | چرخش لاگ | VERIFIED (پیکربندی) / NOT VERIFIED (روی کانتینر زنده) | R | `json-file` با `10m × 3` برای app، nginx و certbot. mongo: `10m × 5`. `docker inspect` اجرا نشده. |
| 4.2 | نبود Secret در لاگ | NOT VERIFIED | R | قالب لاگ Nginx امن است (بدون Query، Cookie و Authorization). لاگ app و Journal واقعی اسکن نشده. |
| 5.1 | مانیتور VPS (کانتینر، دیسک، RAM، CPU) | VERIFIED | H + R | |
| 5.2 | تایمر systemd | VERIFIED | H + R | هر ۶۰ ثانیه. |
| 5.3 | آستانه و تکرار | VERIFIED (کد) | R | دیسک ≥۸۵٪، RAM آزاد <۶۰۰ MiB، گواهی <۱۴ روز، ۲ شکست پیاپی، تکرار هشدار هر ۶ ساعت. |
| 5.4 | Hook و Journal | VERIFIED | H | |
| 5.5 | هشدار و بازیابی | VERIFIED (شبیه‌سازی) | H | شکست واقعی تست نشده. |
| 5.6 | پیامک محلی | NOT VERIFIED | H | `alert.env` وجود ندارد. SMS غیرفعال است. درخواست `sms.ir` هرگز فرستاده نشده. |
| 5.7 | UptimeRobot | VERIFIED | U | |
| 5.8 | اعلان Push اندروید | VERIFIED | U | |
| 5.9 | قطع و وصل واقعی سایت | NOT VERIFIED | H | عمداً تست نشده. |
| 5.10 | مصرف منبع خود مانیتور | NOT VERIFIED | R | خود Runbook آن را NOT VERIFIED می‌داند. |
| 6.1 | `/api/health` پاسخ مورد انتظار | VERIFIED | R + H | کد: `{"status":"ok"}` با `no-store`. وضعیت ۲۰۰ از HTTPS تاریخی است. بدنه پاسخ از VPS در این ممیزی دیده نشده. |
| 6.2 | نبود اطلاعات حساس | VERIFIED | R | بدون DB، Secret یا Env. |
| 7.1 | `.env.production.example` | VERIFIED | R | وجود دارد. جست‌وجوی خودکار مقدار واقعی Secret نیافت. این اسکن ساده است، نه جایگزین `gitleaks`. |
| 7.2 | راهنمای مدیریت Secret | VERIFIED (حداقلی) | R | فقط بخش کوتاه ۶ در Runbook فاز ۹ و بخش D در Runbook مونگو. روش چرخش هر Secret جدا نوشته نشده. |

## ۴. هشدارهای شناخته‌شده Nginx (بدون رفع)

1. **سینتکس منسوخ `listen ... http2`**
   - محل: `deploy/nginx/templates/production.conf.tpl`، خط ۲۲ و ۲۸ (`listen 8443 ssl http2`).
   - اثر: فقط هشدار. عملکرد HTTP/2 مختل نیست.
   - اقدام پیشنهادی: `listen 8443 ssl;` و سپس `http2 on;` در بلوک `server`. با اجرای `scripts/ci/nginx-config-test.sh` بازبینی شود. تغییر در فاز ۹ انجام نشد.
2. **`worker_connections` بیشتر از سقف فایل باز**
   - محل: `deploy/nginx/nginx.conf`، `worker_connections 2048`. `worker_processes auto`. در Compose هیچ `ulimits.nofile` یا `worker_rlimit_nofile` تنظیم نشده است.
   - اثر: ظرفیت واقعی اتصال هم‌زمان کمتر از مقدار تنظیم‌شده می‌شود. در بار سنگین ممکن است خطای کمبود فایل ظاهر شود.
   - اقدام پیشنهادی: `ulimits.nofile` را در Compose برای nginx بالا ببر، یا `worker_connections` را کم کن. بعد از تست بار فاز ۱۲ تصمیم گرفته شود.

## ۵. ریسک‌های باقی‌مانده

1. کانتینر `app` با فایل‌سیستم قابل‌نوشتن و بدون سقف RAM و CPU اجرا می‌شود. نشت حافظه می‌تواند به Mongo و Nginx روی همان VPS آسیب بزند.
2. هشدار فقط از Journal و UptimeRobot می‌آید. پیامک محلی پیکربندی نشده. اگر VPS خاموش شود، فقط UptimeRobot هشدار می‌دهد.
3. تمدید خودکار واقعی گواهی هرگز اجرا نشده. اولین تمدید واقعی نزدیک تاریخ انقضا رخ می‌دهد.
4. هشدار انقضای گواهی روی شکست واقعی تست نشده.
5. قطع واقعی سایت و بازیابی آن تست نشده. مانیتور فقط با شبیه‌سازی آزموده شد.
6. Rate limit، Cache و ۴۱۳ فقط در پیکربندی بررسی شدند، نه در رفتار.
7. CSP وجود ندارد. HSTS روی ۳۱۵۳۶۰۰۰ ثانیه است. برگرداندن آن سخت است.
8. `NEXT_PUBLIC_APP_URL` در Image هنوز می‌تواند آدرس IP و HTTP باشد (طبق Runbook، بخش ۳، مورد ۴). قبل از استفاده واقعی باید به `https://` نهایی تغییر کند و Image دوباره ساخته شود. این مورد در این ممیزی بررسی نشد.
9. Cache تصاویر روی VPS (طبق مسترپرامپت) پیاده نشده. وابستگی کامل به در دسترس بودن ParsPack برای تصاویر.
10. شواهد VPS همه تاریخی‌اند. تطابق HEAD روی VPS با `f45c923` ثابت نشده.

## ۶. موارد NOT VERIFIED / FAILED

**FAILED**
- `read_only` برای `app`.
- محدودیت منابع (`mem_limit`، `cpus`) برای `app`.

**NOT VERIFIED**
- تمدید واقعی گواهی.
- هشدار انقضای گواهی.
- نبود Secret در لاگ‌های واقعی.
- اعمال چرخش لاگ روی کانتینر زنده.
- رفتار واقعی Rate limit، Cache، ۴۱۳ و gzip.
- پیامک محلی.
- قطع و وصل واقعی سایت.
- مصرف منبع مانیتور.
- تطابق HEAD در VPS.

## ۷. تصمیم دروازه خروج

شرط رسمی: «سایت روی دامنه آزمایشی با HTTPS بالا است و هشدارها تست شده‌اند.»

**تصمیم: PASS WITH DOCUMENTED LIMITATIONS**

- بخش HTTPS و دامنه آزمایشی: شواهد تاریخی مستقیم دارد (گواهی واقعی، HTTP/2، ریدایرکت، HSTS).
- بخش هشدار: مسیر Journal، شبیه‌سازی شکست و بازیابی، UptimeRobot و Push اندروید تست شده‌اند. پیامک محلی نه.
- دو مورد FAILED (`read_only` و محدودیت منابع برای app) از شرط رسمی دروازه نیستند. اما در متن فاز ۹ مسترپرامپت صریحاً آمده‌اند. پیشنهاد: قبل از فاز ۱۲ یا در ابتدای فاز ۱۰، با تأیید مالک رفع شوند.
- این PASS به معنای تأیید Production نیست.

## ۸. فاز بعد

فاز ۱۰ (سامانه Backup) **شروع نشده** و بدون تأیید صریح مالک شروع نمی‌شود. چرخش Secretها طبق برنامه بعد از فاز ۱۳ و قبل از فاز ۱۴ است.
