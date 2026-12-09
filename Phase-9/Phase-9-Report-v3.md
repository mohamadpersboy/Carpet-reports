# گزارش Phase 9 — نسخه ۳ (ثبت نتایج ممیزی فقط‌خواندنی VPS)

- تاریخ: ۱۰ دسامبر ۲۰۲۶
- مبنا: `Phase-9/Phase-9-Report.md` (نسخه ۲). نسخه ۲ دست‌نخورده می‌ماند و این فایل مستقل است.
- مخزن برنامه: `mohamadpersboy/storefront`، شاخه `docker-migration`. آخرین HEAD ثبت‌شده در گزارش قبلی: `f45c923f918883eb2b4fe94c1d600634828b1f0f`.
- دامنه بررسی: `staging.saghatchi.ir`
- این نسخه فقط مستندسازی است. Phase 10 شروع نشده. هیچ تغییری در VPS، Compose، Nginx، DNS، ParsPack، Secretها یا مخزن `storefront` اعمال نشده.

## ۱. چه چیزی عوض شد

- نتایج دستورهای فقط‌خواندنی VPS که مالک پروژه اجرا کرده، ثبت شد.
- **شفافیت درباره منبع شواهد:** این خروجی‌ها را من اجرا نکرده‌ام. مالک پروژه آن‌ها را اجرا و متن خروجی را به من داده است. من درستی خروجی‌ها را مستقل راستی‌آزمایی نکرده‌ام. برچسب‌ها همین را نشان می‌دهند.
- وضعیت یک مورد از NOT VERIFIED به PASS (Gzip) و یک مورد به PASS روی VPS (Cache استاتیک) رفت. چند مورد دیگر با شواهد VPS تقویت شد. F1 و F2 و F3 همچنان FAIL هستند.

## ۲. برچسب‌های شاهد

- **VPS Verified (خروجی اجرای کاربر):** خروجی دستور روی VPS، به‌دست مالک پروژه اجرا شده و متنش در دستور تکمیلی آمده.
- **CI Verified:** تست CI با Nginx یا Docker واقعی، نه روی VPS.
- **Static Review:** بازبینی ایستای کد و پیکربندی مخزن.
- **Simulated:** تست با ابزارهای جعلی (`docker` و `curl` ساختگی) یا شبیه‌سازی شکست.
- **User Confirmed:** تأیید کاربر درباره سرویس خارجی.
- **NOT VERIFIED:** شاهد کافی نیست.
- «تاریخی» یعنی از گزارش‌های قبلی همین گفت‌وگو و در این نوبت دوباره اجرا نشده.

## ۳. شواهد جدید VPS

### ۳.۱ Docker Inspect و Stats (VPS Verified)

| کانتینر | read_only | حافظه | `nano_cpus` | pids | restart | لاگ |
|---|---|---|---|---|---|---|
| `storefront-app` | false | 0 (بدون سقف) | 0 (بدون سقف) | `<no value>` | `unless-stopped` | json-file، `10m × 3` |
| `storefront-nginx` | true | 268435456 (256 MiB) | 0 | 256 | `unless-stopped` | json-file، `10m × 3` |
| `storefront-mongo` | true | 3489660928 (3328 MiB = 3.25 GiB) | 0 | `<no value>` | `unless-stopped` | json-file، `10m × 5` |

نمونه لحظه‌ای `docker stats` (یک نمونه، نه روند):

| کانتینر | CPU | حافظه مصرفی / سقف | PIDs |
|---|---|---|---|
| nginx | 0.00% | 15.82 MiB / 256 MiB | 8 |
| app | 0.20% | 144 MiB / 9.708 GiB (سقف میزبان، چون سقف کانتینر ندارد) | 11 |
| mongo | 117.62% | 361.6 MiB / 3.25 GiB | 106 |

تفسیر:
- `mem=0` برای app یعنی سقف حافظه تنظیم نشده. `nano_cpus=0` یعنی سقف CPU تنظیم نشده.
- `pids=<no value>` برای app را صفر فرض نکرده‌ام. سقف PID برای app از Inspect به‌تنهایی نتیجه نمی‌دهد. اما بازبینی ایستای `docker-compose.prod.yml` (گزارش نسخه ۲) هم هیچ `pids_limit` برای app نشان می‌دهد. به‌همین دلیل «سقف PID برای app تنظیم نشده» را با شاهد ترکیبی FAIL نگه می‌دارم.
- `pids=<no value>` برای mongo هم دیده شد. این الزام فاز ۹ برای mongo نبود؛ فقط مشاهده است.
- ۱۴۴ MiB مصرف app یک نمونه لحظه‌ای است و مبنای تعیین `mem_limit` نیست.
- ۱۱۷٫۶۲٪ CPU برای Mongo یک نمونه است. بدون روند و اطلاع از بار کاری، آن را مشکل ثبت نمی‌کنم.

### ۳.۲ SSL و تایمرها (VPS Verified)

- subject: `CN = staging.saghatchi.ir`، issuer: `O = Let's Encrypt, CN = YE2`، `notAfter = Mar 9 19:28:21 2027 GMT`.
- تایمر مانیتور فعال و در حال اجرا است (آخرین اجرا ۴۵ ثانیه پیش، بعدی ۱۴ ثانیه دیگر).
- تایمر تمدید گواهی در فهرست هست و اجرای بعدی ۵ ساعت و ۴۵ دقیقه دیگر است. `LAST` برابر `n/a` است، یعنی از آخرین بوت این تایمر هنوز اجرا نشده.
- وجود تایمر تمدید موفق را ثابت نمی‌کند. هیچ تمدید دستی انجام نشد.

**مشاهده‌ای که نیاز به بررسی دارد (خارج از دامنه فاز ۹):** دستور `systemctl list-timers 'storefront-*'` فقط ۲ تایمر نشان داد (مانیتور و تمدید). مخزن تایمرهای `storefront-notifications-0630`، `storefront-notifications-0730` و `storefront-topup-reconcile` را هم تعریف می‌کند (فاز ۸٫۱). اینکه روی VPS نصب نیستند، غیرفعال‌اند یا نام‌شان خروجی را متفاوت کرده، از این خروجی معلوم نیست. این را نتیجه‌گیری نمی‌کنم؛ فقط ثبت می‌کنم. بررسی: `systemctl list-unit-files 'storefront-*' --no-pager`.

### ۳.۳ Gzip و سرآیندها (VPS Verified)

درخواست `HEAD` با `Accept-Encoding: gzip` به صفحه اصلی: `HTTP/2 200`، `content-encoding: gzip`، `strict-transport-security: max-age=31536000`، `x-content-type-options: nosniff`.

- این فقط پاسخ همین یک درخواست به `/` است. Gzip برای مسیرها و انواع MIME دیگر در این نمونه دیده نشد.
- دستور فقط این چهار هدر را فیلتر کرد. درباره `X-Frame-Options`، `Referrer-Policy`، `Permissions-Policy` و CSP نتیجه جدیدی ندارم. وضعیت قبلی این‌ها (CI) بدون تغییر می‌ماند. CSP همچنان وجود ندارد (Static Review).

### ۳.۴ Cache استاتیک (VPS Verified)

برای `/_next/static/chunks/34e_038d40cem.css`: درخواست اول `x-cache-status: MISS` و دوم `HIT`، `cache-control: public, max-age=31536000, immutable`، و ETag یکسان.

### ۳.۵ اسکن الگوهای حساس در لاگ (VPS Verified، محدود)

- لاگ کانتینر app (۲۴ ساعت اخیر): ۰ تطابق. Journal (۲۴ ساعت اخیر): ۰ تطابق.
- **محدودیت:** فقط الگوهای `x-api-key`، `authorization:`، `bearer `، URL مونگو با رمز، `AUTH_SECRET`، `password=` جست‌وجو شد. این نتیجه تضمین نمی‌کند هیچ Secret یا PII در لاگ‌ها نیست. جایگزین ممیزی کامل لاگ یا DLP نیست. لاگ Nginx در این اسکن نبود (قالب امن آن در CI سنجیده شده بود). شماره موبایل (PII) که ممکن است در بدنه خطای sms.ir بیاید با این الگوها جست‌وجو نشد.

### ۳.۶ بودجه RAM (VPS Verified، خروجی `mongo-sizing.sh`)

- RAM کل ۹۹۴۰ MiB، آزاد در لحظه اجرا ۸۹۵۸ MiB، Swap ۴۰۹۵ MiB، ۶ CPU.
- رزروها: OS و Docker برابر ۱۰۲۴، app برابر ۱۵۳۶، edge برابر ۵۱۲، `mongod` دیگر ۰. باقی‌مانده برای این `mongod` برابر ۶۸۶۸ MiB.
- مقدار محاسبه‌شده: `MONGO_WT_CACHE_GB=2.75` و `MONGO_MEM_LIMIT=3840m`.
- اسکریپت اعلام کرد: `no other host mongod found`.

**دو اختلاف نیازمند بررسی (هیچ‌چیز تغییر داده نشد):**
1. **`mongod` دیگر روی میزبان.** `CLAUDE.md` (بخش وضعیت VPS) می‌گوید روی همین سرور یک `mongod` بومی برای پروژه‌ای دیگر هست. این مشاهده جدید آن را تأیید نمی‌کند. دلیل (حذف شده، متوقف است، یا اسکریپت آن را ندیده) نامعلوم است. پس آن فرض در گزارش نسخه ۲ (بخش ۵، F2) دیگر تأییدشده نیست.
2. **سقف حافظه Mongo.** Inspect ۳۳۲۸ MiB را نشان می‌دهد و اسکریپت ۳۸۴۰ MiB محاسبه کرد (۵۱۲ MiB اختلاف). دلیل اختلاف از این شواهد معلوم نیست (مثلاً مقدار زمان تنظیم اولیه با ورودی دیگری). خروجی اسکریپت دستور تغییر نیست و مقدار تغییر نکرد.

همچنین رزرو ۱۵۳۶ MiB برای app یک بودجه برنامه‌ریزی است، نه اندازه‌گیری مصرف واقعی.

## ۴. جدول وضعیت به‌روزشده

| الزام | وضعیت v2 | وضعیت v3 | شاهد |
|---|---|---|---|
| App `read_only` (F1) | FAIL | **FAIL** | VPS Verified: `ro=false` + Static Review |
| App `mem_limit` (F2) | FAIL | **FAIL** | VPS Verified: `mem=0` |
| App `cpus` (F2) | FAIL | **FAIL** | VPS Verified: `nano_cpus=0` |
| App `pids_limit` (F2) | FAIL | **FAIL** | Inspect `<no value>` (صفر فرض نشد) + Static Review |
| Nginx `read_only` | PASS (Static) | PASS | VPS Verified |
| Nginx حافظه و PID | PASS (Static) | PASS (۲۵۶ MiB، ۲۵۶ PID) | VPS Verified |
| Mongo `read_only` | PASS (Static) | PASS | VPS Verified |
| Mongo سقف حافظه | پویا | ۳.۲۵ GiB (اختلاف با sizing: بخش ۳٫۶) | VPS Verified؛ اختلاف باز |
| `restart: unless-stopped` | PASS (Static) | PASS (پیکربندی اعمال‌شده) | VPS Verified |
| رفتار Restart پس از Reboot یا kill | NOT VERIFIED | NOT VERIFIED | — |
| چرخش لاگ (پیکربندی روی کانتینر زنده) | NOT VERIFIED | PASS (پیکربندی) | VPS Verified: `10m×3`، `10m×5` |
| `cap_drop` app | PASS (Static) | PASS (Static)؛ در این Inspect نبود | Static Review |
| HTTPS | PASS (تاریخی + CI) | PASS | VPS Verified |
| HTTP/2 | PASS (تاریخی + CI) | PASS | VPS Verified |
| Gzip | NOT VERIFIED | **PASS** (فقط پاسخ `/`) | VPS Verified |
| HSTS | PASS (تاریخی) | PASS (`max-age=31536000`) | VPS Verified |
| `X-Content-Type-Options` | PASS (CI) | PASS | VPS Verified + CI |
| سایر هدرها و CSP | CI؛ CSP ندارد | بدون تغییر | CI + Static Review |
| Cache `/_next/static` | PASS (CI) / NOT VERIFIED (VPS) | **PASS (VPS + CI)** | VPS Verified: MISS → HIT |
| Cache `/media` (F3) | FAIL | **FAIL** | Static Review؛ تصمیم مالک ثبت نشده |
| گواهی Let's Encrypt | PASS (تاریخی) | PASS (تا ۹ مارس ۲۰۲۷) | VPS Verified |
| تایمر تمدید | PASS (تاریخی) | وجود تایمر تأیید شد | VPS Verified |
| تمدید واقعی گواهی | NOT VERIFIED | NOT VERIFIED | — |
| هشدار انقضا | NOT VERIFIED | NOT VERIFIED | Simulated فقط |
| الگوهای حساس در لاگ app | NOT VERIFIED | PASS — بدون تطبیق در اسکن محدود | VPS Verified (محدود) |
| الگوهای حساس در Journal | NOT VERIFIED | PASS — بدون تطبیق در اسکن محدود | VPS Verified (محدود) |
| لاگ Nginx بدون Secret | PASS (CI) | PASS (CI)؛ در اسکن VPS نبود | CI |
| Rate limit، `client_max_body_size` | PASS (CI) | PASS (CI)؛ روی VPS تست نشد | CI |
| مانیتور، Hook، هشدار شبیه‌سازی‌شده | PASS (تاریخی) | بدون تغییر | تاریخی + Simulated |
| UptimeRobot و Push اندروید | PASS | PASS | User Confirmed |
| قطع واقعی سایت و هشدار | NOT VERIFIED | NOT VERIFIED | — |
| پیامک محلی | NOT VERIFIED | NOT VERIFIED | — |
| مصرف منبع خود مانیتور | NOT VERIFIED | NOT VERIFIED | — |
| تطابق HEAD روی VPS با `f45c923` | NOT VERIFIED | **NOT VERIFIED** | بررسی نشده |
| RAM sizing | مقدار قدیمی | خروجی جدید ثبت شد؛ اختلاف باز | VPS Verified |

## ۵. موارد باز و تصمیم‌های مالک

**F1 — `read_only` برای app (FAIL).** `ReadonlyRootfs=false`. قبل از فعال‌سازی باید مسیرهای نوشتنی Next.js و ISR و Image Optimizer بررسی و روی Staging آزموده شوند. طرح زیر پیشنهادی است، نه پیاده‌سازی:
```yaml
app:
  read_only: true
  tmpfs:
    - /tmp:rw,noexec,nosuid,size=64m,uid=1001,gid=1001
  volumes:
    - app_next_cache:/app/.next/cache   # یا tmpfs
```
تا آزمایش `EROFS` روی Staging، اثر آن بر ISR نامعلوم است.

**F2 — منابع app (FAIL).** مقادیر پیشنهادی (تخمینی، تأییدنشده): `mem_limit: 1536m`، `memswap_limit: 1536m`، `cpus: "3.0"`، `pids_limit: 512`. پیش از اعمال باید مصرف عادی و زیر بار اندازه‌گیری شود. یک نمونه ۱۴۴ MiB کافی نیست. جمع سقف‌ها با ۹۹۴۰ MiB RAM باید دوباره سنجیده شود، با توجه به اینکه اختلاف Mongo (۳۳۲۸ در برابر ۳۸۴۰) و وضعیت `mongod` دیگر روشن نشده.

**F3 — `/media` (FAIL).** تصمیم مالک ثبت نشده: A (پذیرش وضعیت فعلی و اصلاح مستندات)، B (مسیر هم‌دامنه `/media/` با Proxy و Cache)، C (حفظ `media.saghatchi.ir` و Volume برای کش `next/image`).

**سایر موارد باز:**
- تمدید واقعی گواهی؛ قطع واقعی سایت و هشدار؛ پیامک محلی؛ مصرف منبع مانیتور؛ CSP.
- رفتار Restart پس از Reboot سرور.
- مقدار `NEXT_PUBLIC_APP_URL` در Image فعلی.
- هشدارهای Nginx: `listen ... http2` منسوخ و `worker_connections` بدون `ulimits.nofile`.
- `README.md` قدیمی است.
- تطابق HEAD فعلی VPS با `f45c923`.
- اختلاف سقف حافظه Mongo و خروجی sizing؛ وضعیت `mongod` دیگر.
- فقط دو تایمر `storefront-*` در فهرست دیده شد (بخش ۳٫۲).

## ۶. نتیجه رسمی دروازه فاز ۹

**PASS WITH DOCUMENTED LIMITATIONS — Conditional Gate Status**

این وضعیت به معنی تکمیل تمام الزامات فاز ۹ یا تأیید Production نیست. سه الزام (F1، F2، F3) FAIL و چند الزام NOT VERIFIED هستند.

## ۷. وضعیت Push

- **PUSH BLOCKED.** در محیط اجرا احراز هویت امن و از پیش‌تنظیم‌شده‌ای برای Git موجود نیست (بررسی: متغیر Secret، `credential helper`، `gh`، `~/.git-credentials`، `~/.netrc`). از Token موجود در فایل‌های متنی یا دستورهای پروژه استفاده نکردم.
- این فایل فقط محلی است: `Phase-9/Phase-9-Report-v3.md`. در `Carpet-reports` فقط نسخه ۱ (Commit `192a410`) ثبت شده.
- نسخه ۲ (`Phase-9-Report.md`) در Sandbox فقط محلی است و هنوز Push نشده. نسخه ۱ همان است که قبلاً Push شد.
- Phase 10 شروع نشده و منتظر تأیید صریح مالک است.
