# Phase 9 — F2: ارزیابی محدودیت منابع (Resource Limits Assessment)

> **نوع سند:** مستندسازی شواهدی که مالک پروژه مستقیماً از VPS جمع کرده است.
> **نقش Claude:** فقط ثبت و تحلیل. هیچ دستوری روی VPS اجرا نشده و هیچ اتصال جدیدی برقرار نشده است.
> **زمان جمع‌آوری شواهد:** 2026-12-10T21:27 UTC
> **بدون Secret:** این گزارش Token، رمز یا مقدار `.env` ندارد.

**برچسب‌ها:**
- **VERIFIED** — مالک مستقیماً مشاهده و ارائه کرده است.
- **INFERRED** — از شواهد موجود نتیجه گرفته شده است.
- **NOT VERIFIED** — شاهد در دسترس نیست.
- **NOT TESTED** — آزمون اجرا نشده است.

---

## ۱. خلاصه اجرایی

**یافته اصلی (VERIFIED):** کانتینر Production با نام `storefront-app` هیچ محدودیت صریح RAM، CPU یا PID ندارد.

- `MemoryLimitBytes = 0`، `MemorySwapLimitBytes = 0`
- `NanoCPUs = 0`، `CpuQuota = 0`، `CpuPeriod = 0`
- `PidsLimit` تعریف نشده است.
- فایل `docker-compose.prod.yml` هم `mem_limit`، `cpus` و `pids_limit` برای سرویس `app` ندارد.

در مقابل، `staging-app` محدودیت دارد (1 GiB RAM، 1.5 CPU، 512 PID). پس Staging و Production از نظر منابع هم‌سطح نیستند. رفتار Staging زیر فشار، نماینده Production نیست.

**سایر نکات:**
- میزبان سالم است: Swap مصرف‌نشده، PSI صفر، هر پنج کانتینر Healthy، بدون OOMKilled و بدون Restart (همه در لحظه Snapshot).
- مقدار `1536m / 1536m / 3.0 CPU / 512 PIDs` فقط پیشنهاد اولیه و **تأییدنشده** است. هیچ جا اعمال نشده است.
- هیچ تست فشار انجام نشده. Snapshot فعلی ظرفیت زیر بار سنگین را ثابت نمی‌کند.

**وضعیت:** ارزیابی = **PARTIAL**. نتیجه الزام F2 = **FAIL** (طبق جمع‌بندی مالک). جزئیات در بخش ۱۳.

---

## ۲. خط پایه Git و محیط

| مورد | وضعیت |
|---|---|
| Branch مهاجرت `docker-migration` | NOT VERIFIED (در شواهد این سند نیامده) |
| HEAD و Commitهای اخیر Storefront | NOT VERIFIED |
| مسیر Compose روی VPS | `/opt/storefront/repo` (VERIFIED از لیبل‌ها) |
| خواندن `CLAUDE.md`، `README.md` و گزارش‌های قبلی Phase 9 توسط Claude در این جلسه | NOT VERIFIED (انجام نشده؛ شواهد از مالک آمده است) |

تغییری در مخزن Storefront داده نشده است.

---

## ۳. ظرفیت واقعی VPS

VERIFIED (Snapshot در 2026-12-10T21:27 UTC):

| مشخصه | مقدار |
|---|---|
| Hostname | mohammad-hossen-zanjani-58 |
| OS / Kernel | Ubuntu / 5.15.0-204-generic |
| CPU | 6 vCPU، Intel Xeon E5-2680 v4 @ 2.40GHz |
| RAM کل | 9.7 GiB |
| RAM Available | حدود 8.5 GiB |
| RAM Free | حدود 4.1 GiB |
| RAM Used | حدود 906 MiB |
| Buff/Cache | حدود 4.8 GiB |
| Swap کل / مصرف‌شده | 4.0 GiB / صفر |
| Load Average | 0.47 / 0.44 / 0.45 |
| Memory PSI (avg10/60/300) | 0.00 / 0.00 / 0.00 |
| دیسک | `/dev/sda2`، 89 GiB کل، 14 GiB مصرف، 72 GiB آزاد (17%) |
| Docker | 29.10.1 |
| Cgroup | v2، Driver: systemd |

**مقایسه با مقدار تاریخی:** مقدارهای قبلی (9.7 GiB RAM، 6 vCPU، 4 GiB Swap) با Snapshot فعلی یکسان‌اند (VERIFIED).

**Mongo بومی پروژه دیگر:** وجود یا مصرف آن در داده‌های این ممیزی نیامده است → **NOT VERIFIED**. لیست پردازش‌های پرمصرف (`ps aux --sort=-%mem`) هم در شواهد نیست → **NOT VERIFIED**.

---

## ۴. محدودیت‌های کانتینرهای Production

| کانتینر | وضعیت | Health | OOMKilled | Restart | RAM Limit | RAM+Swap Limit | CPU | PIDs | ReadonlyRootfs | پورت |
|---|---|---|---|---|---|---|---|---|---|---|
| `storefront-app` | Running | Healthy | false | 0 | **0 (بدون محدودیت)** | **0** | **0 (بدون محدودیت)** | **تعریف نشده** | false | 127.0.0.1:3000 |
| `storefront-mongo` | Running | Healthy | false | 0 | 3489660928 (3.25 GiB) | 6979321856 (6.5 GiB) | 0 | تعریف نشده | true | منتشر نشده |
| `storefront-nginx` | Running | Healthy | false | 0 | 268435456 (256 MiB) | 536870912 (512 MiB) | 0 | 256 | true | 80/443 عمومی |

همه مقدارهای جدول: **VERIFIED** (Docker Inspect).

### یافته اصلی: `storefront-app` بدون محدودیت

> ⚠️ **VERIFIED:** RAM، CPU و PID برای Production App هیچ سقفی ندارد.

- عدد `9.708 GiB` در `docker stats` سقف اختصاصی کانتینر نیست. چون Memory Limit تعریف نشده، Docker حافظه میزبان را به‌عنوان مخرج نشان می‌دهد (VERIFIED).
- **INFERRED:** اگر App دچار نشت حافظه، Fork بی‌پایان یا پردازش تصویر سنگین شود، می‌تواند تا سقف میزبان رشد کند. OOM Killer میزبان آن‌گاه ممکن است قربانی را بر اساس `oom_score` انتخاب کند، نه لزوماً App. Mongo یا Nginx هم در معرض خطر هستند.
- **INFERRED:** CPU بدون سقف می‌تواند Mongo و Nginx را در رقابت CPU تحت فشار بگذارد.

---

## ۵. محدودیت‌های کانتینرهای Staging

| کانتینر | وضعیت | Health | OOMKilled | Restart | RAM Limit | RAM+Swap Limit | CPU | PIDs | ReadonlyRootfs | پورت |
|---|---|---|---|---|---|---|---|---|---|---|
| `staging-app` | Running | Healthy | false | 0 | 1073741824 (1 GiB) | 2147483648 (2 GiB) | NanoCPUs=1500000000 (1.5 CPU) | 512 | true | 127.0.0.1:3100 |
| `staging-mongo` | Running | Healthy | false | 0 | 1 GiB | 2 GiB | 0 | تعریف نشده | true | منتشر نشده |

همه مقدارها: **VERIFIED**. Image Staging App: `ghcr.io/mohamadpersboy/storefront:staging-isr0-b5ba019...`.

نکته: `CpuQuota = 0` در `staging-app` به معنی نبود محدودیت CPU نیست. محدودیت از طریق `NanoCPUs` اعمال شده است (VERIFIED).

مقدارهای تاریخی Staging (1 GiB، 1.5 CPU، 512 PID) با Runtime فعلی یکسان‌اند (VERIFIED).

---

## ۶. تطبیق Compose و لیبل‌های کانتینر

### Production (VERIFIED از لیبل‌های `com.docker.compose.*`)

| کانتینر | Project | Service | فایل Compose | Working Dir |
|---|---|---|---|---|
| `storefront-app` | storefront | app | `/opt/storefront/repo/docker-compose.prod.yml` | `/opt/storefront/repo` |
| `storefront-nginx` | storefront | nginx | `/opt/storefront/repo/docker-compose.prod.yml` | `/opt/storefront/repo` |
| `storefront-mongo` | storefront-mongo | mongo | `/opt/storefront/repo/docker-compose.mongo.yml` | `/opt/storefront/repo` |

Mongo در Project جدا اجرا می‌شود (`storefront-mongo`)، نه در Project `storefront`.

### تطبیق مقدار Compose با Runtime

| سرویس | Compose (VERIFIED) | Runtime (VERIFIED) | نتیجه |
|---|---|---|---|
| nginx | `mem_limit: 256m` (خط 57)، `pids_limit: 256` (خط 58) | 256 MiB، 256 PID | منطبق |
| mongo | `mem_limit: ${MONGO_MEM_LIMIT:?...}` (خط 35)، بخش `ulimits` (خط 39) | 3.25 GiB | مقدار Compose یک متغیر است و مقدار آن دیده نشده؛ تطبیق عددی **NOT VERIFIED**. (INFERRED: Runtime از همان متغیر آمده است.) |
| app | هیچ `mem_limit`/`cpus`/`pids_limit` پیدا نشد | همه صفر/تعریف‌نشده | منطبق (نبود محدودیت از هر دو سو تأیید شد) |
| certbot | `mem_limit: 256m` (خط 91) | کانتینر در این Snapshot نبود | وضعیت اجرایی **NOT VERIFIED** |

- `MemorySwap` برای Nginx و Mongo دو برابر RAM است. در Compose خطی برای `memswap_limit` گزارش نشده. **INFERRED:** مقدار پیش‌فرض Docker (۲× `mem_limit`) اعمال شده است.
- **Staging:** فایل Compose و تنظیمات متناظر در این ممیزی شناسایی نشد. منشأ Staging = **NOT VERIFIED**. مقدارهای Runtime آن VERIFIED هستند. لیبل‌های Compose دو کانتینر Staging هم ارائه نشده → **NOT VERIFIED**.
- `restart` policy کانتینرها در شواهد نیامده → **NOT VERIFIED**.

---

## ۷. مصرف فعلی منابع

`docker stats --no-stream` (VERIFIED، فقط یک Snapshot):

| کانتینر | RAM | سقف نمایش‌داده‌شده | CPU | PIDs |
|---|---|---|---|---|
| `staging-app` | 103.4 MiB | 1 GiB | 0.17% | 11 |
| `staging-mongo` | 198.3 MiB | 1 GiB | 2.69% | 78 |
| `storefront-nginx` | 16.21 MiB | 256 MiB | 0% | 8 |
| `storefront-app` | 151.2 MiB | 9.708 GiB (سقف میزبان، نه سقف کانتینر) | 15.84% | 11 |
| `storefront-mongo` | 249.1 MiB | 3.25 GiB | 2.31% | 92 |

جمع RAM پنج کانتینر در این Snapshot: حدود **718 MiB** (محاسبه ساده از جدول بالا؛ INFERRED از VERIFIED). مصرف کل میزبان حدود 906 MiB است که سهم OS و سایر پردازش‌ها را هم شامل می‌شود.

> ⚠️ این اعداد فقط یک لحظه‌اند. نماینده مصرف زیر بار سنگین، Upload تصویر بزرگ یا اوج ترافیک نیستند.

---

## ۸. بودجه کل منابع

### سقف سخت، مصرف واقعی و ظرفیت رزرو

- **سقف سخت (Hard limit):** حداکثری که کرنل اجازه می‌دهد. همه کانتینرها هم‌زمان به سقف خود نمی‌رسند.
- **مصرف واقعی:** آنچه اکنون استفاده می‌شود (حدود 718 MiB برای کانتینرها).
- **ظرفیت رزرو:** حافظه‌ای که برای OS، Cache فایل و اوج مصرف باید آزاد بماند.

### جمع سقف‌ها (INFERRED، محاسبه از مقدارهای VERIFIED)

RAM کل = 9.7 GiB ≈ 9933 MiB.

| بخش | سقف (MiB) |
|---|---|
| `storefront-mongo` | 3328 |
| `storefront-nginx` | 256 |
| `staging-app` | 1024 |
| `staging-mongo` | 1024 |
| **جمع چهار کانتینر محدودشده** | **5632** |
| `storefront-app` (فعلاً بدون سقف) | نامحدود |
| App با پیشنهاد اولیه 1536m | 1536 |
| **جمع با پیشنهاد اولیه** | **7168** |
| باقی‌مانده از RAM کل | حدود 2765 |
| رزرو پیشنهادی برای OS (طبق `mongo-sizing.sh`) | 1024 |
| **حاشیه باقی‌مانده پس از رزرو OS** | **حدود 1741** |

نکات:
- رزرو Edge (512 MiB) در `mongo-sizing.sh` با سقف Nginx (256 MiB) یکی نیست. بودجه Edge از سقف Nginx بزرگ‌تر است. تفاوت آن **NOT VERIFIED** است.
- Staging (2 GiB سقف) روی همان میزبان Production اجرا می‌شود. اگر Staging متوقف شود، حاشیه بزرگ‌تر می‌شود. این تصمیم خارج از F2 است.
- مصرف Mongo بومی پروژه دیگر در محاسبه نیامده، چون شاهدی نیست → **NOT VERIFIED**.
- Page Cache (حدود 4.8 GiB در Snapshot) قابل بازپس‌گیری است و "مصرف" محسوب نمی‌شود.

**نتیجه (INFERRED):** با سقف 1536 MiB برای App، جمع سقف‌ها از RAM میزبان کمتر می‌ماند. اما بدون سقف، App محدودیتی ندارد و تضمین بودجه وجود ندارد.

---

## ۹. ارزیابی مقدارهای پیشنهادی

> این مقدارها **تأییدنشده** هستند. هیچ‌کدام روی Production یا Staging اعمال یا اعتبارسنجی نشده‌اند.

```yaml
app:
  mem_limit: 1536m
  memswap_limit: 1536m
  cpus: "3.0"
  pids_limit: 512
```

منشأ 1536: مقدار `RESERVE_APP_MB` در `mongo-sizing.sh` (بودجه: App 1536 + OS 1024 + Edge 512 MiB). بودجه رزرو است، نه نتیجه اندازه‌گیری.

| مقدار | ارزیابی | برچسب |
|---|---|---|
| `mem_limit: 1536m` | مصرف فعلی App حدود 151 MiB است، پس سقف 1536 MiB حدود ده برابر مصرف Snapshot است. Sharp می‌تواند تصویر تا 40 مگاپیکسل را Decode کند؛ یک بافر RGBA چنین تصویری حدود 160 MB است. چند Upload هم‌زمان، رشد Heap و بافرهای Sharp سقف را بالا می‌برند. 1536 به‌نظر معقول است، اما با هیچ اندازه‌گیری تأیید نشده. | INFERRED. کفایت: NOT VERIFIED |
| `memswap_limit: 1536m` | برابر `mem_limit` یعنی کانتینر Swap ندارد. در رسیدن به سقف، به‌جای کند شدن، Process کشته می‌شود. این رفتار رفتار قابل‌پیش‌بینی می‌دهد و از Thrash روی دیسک جلوگیری می‌کند. جایگزین‌ها: مقدار بزرگ‌تر (کمی Swap) یا حذف مقدار. انتخاب سیاست Swap تصمیم مالک است. | INFERRED. تصمیم: منتظر مالک |
| `cpus: "3.0"` | VPS شش vCPU دارد. سقف 3.0 نیمی از CPU را به App می‌دهد و بقیه برای Mongo، Nginx و OS می‌ماند. این سقف Throttle است، نه رزرو؛ برای تضمین سهم CPU باید از `cpu_shares` یا روش دیگر استفاده شود. Staging هم 1.5 CPU سقف دارد. کفایت 3.0 زیر بار اندازه‌گیری نشده. | INFERRED. کفایت: NOT VERIFIED |
| `pids_limit: 512` | App فعلاً 11 PID دارد. 512 فاصله بزرگی دارد و با Staging یکسان است. Thread Pool Node و Threadهای Sharp در این سقف جا می‌شوند. هیچ آزمونی برای رسیدن به سقف انجام نشده. | INFERRED. کفایت: NOT VERIFIED |

### اگر App به سقف حافظه برسد (INFERRED)

کرنل (cgroup OOM) یک Process داخل کانتینر را می‌کشد. اگر Process اصلی کشته شود، درخواست‌های در حال اجرا قطع می‌شوند و کانتینر مطابق سیاست Restart دوباره بالا می‌آید. سیاست Restart واقعی دیده نشده → NOT VERIFIED. در این حالت `OOMKilled=true` و `RestartCount` افزایش می‌یابد. این رفتار تست نشده است (NOT TESTED).

### آیا حاشیه برای OS و سرویس‌های دیگر کافی است؟

طبق محاسبه بخش ۸ (INFERRED) حدود 1741 MiB پس از رزرو OS باقی می‌ماند. این عدد فقط روی سقف‌ها بنا شده و Mongo بومی پروژه دیگر را شامل نمی‌شود. کفایت نهایی NOT VERIFIED است.

---

## ۱۰. ریسک‌های OOM و تمام‌شدن منابع

| ریسک | وضعیت فعلی | برچسب |
|---|---|---|
| OOM میزبان به‌خاطر App بدون سقف | ممکن؛ App محدودیتی ندارد | INFERRED |
| Docker OOM Kill برای Mongo (سقف 3.25 GiB) | مصرف فعلی 249 MiB؛ خطر کم در Snapshot، اما زیر بار نامشخص | NOT VERIFIED |
| رقابت CPU | App و Mongo هیچ‌کدام سقف CPU ندارند | INFERRED |
| تمام‌شدن PID در App | بدون `pids_limit`؛ Fork-bomb یا نشت Thread محدود نمی‌شود | INFERRED |
| Swap | مصرف صفر؛ 4 GiB آزاد. سقف `memswap` Mongo اجازه می‌دهد تا 3.25 GiB از Swap میزبان بگیرد | VERIFIED (آمار)، INFERRED (نتیجه) |
| Sharp روی تصویر بزرگ | بافر Decode تا حدود 160 MB برای هر تصویر 40 مگاپیکسلی | INFERRED. مصرف واقعی: NOT TESTED |
| پایداری Staging به‌عنوان نماینده Production | محدودیت‌ها متفاوت‌اند، پس نماینده نیست | VERIFIED (تفاوت)، INFERRED (نتیجه) |

**شواهد OOM:**
- `OOMKilled=false` و `RestartCount=0` در هر پنج کانتینر (VERIFIED).
- جست‌وجو در 250 ورودی اخیر Journal کرنل برای OOM / Killed process نتیجه‌ای نداد (VERIFIED).
- Memory PSI صفر و Swap مصرف‌نشده (VERIFIED).
- **محدودیت:** نبود OOM در این خروجی‌ها اثبات نمی‌کند که در کل تاریخ سرور OOM رخ نداده است. ثبت: **NOT VERIFIED**.

---

## ۱۱. برنامه تست پیشنهادی (فقط Staging، اجرا نشده)

وضعیت همه آزمون‌ها: **NOT TESTED**. تست سنگین به Phase 12 موکول است. موفقیت در Staging، ایمنی Production را به‌خودی‌خود ثابت نمی‌کند.

| # | هدف | پیش‌شرط | روش | معیار | نتیجه مورد انتظار | شکست | بازیابی |
|---|---|---|---|---|---|---|---|
| T1 | مصرف عادی | Staging Healthy | چند دقیقه مرور صفحات و API سبد | RAM، CPU، PID (`docker stats`) | مصرف پایدار، بدون Restart | رشد پیوسته RAM | بررسی لاگ؛ Restart فقط Staging |
| T2 | Sharp و آپلود تصویر | Staging با داده تستی؛ تصویر تا 40MP | آپلود تدریجی تصویر بزرگ، سپس چند آپلود هم‌زمان | اوج RAM، زمان پاسخ، `OOMKilled` | اوج زیر سقف، آزاد شدن حافظه بعد از پایان | OOMKilled یا نشت حافظه | Restart Staging؛ کاهش هم‌زمانی |
| T3 | نزدیک سقف حافظه | همان سقف Staging (1 GiB) یا سقف آزمایشی جدا | افزایش تدریجی بار حافظه تا نزدیک سقف | RAM، خطای 5xx، رفتار GC | رفتار قابل‌پیش‌بینی؛ تشخیص نزدیکی به سقف | رفتار نامعلوم یا قفل شدن | Restart Staging |
| T4 | رفتار OOM و بازیابی | موافقت مالک؛ فقط Staging | رسیدن عمدی به سقف در Staging | `OOMKilled`، `RestartCount`، زمان بازیابی، Health | Kill، Restart خودکار، Healthy شدن | عدم Restart یا آسیب داده | Recreate کانتینر Staging |
| T5 | سقف PID | Staging | ایجاد Process/Thread تا نزدیک 512 | تعداد PID، خطای Fork، Health | خطای محدود بدون اثر بر میزبان | اثر روی سرویس‌های دیگر | Restart Staging |
| T6 | رقابت CPU | Staging؛ بدون لمس Production | بار CPU روی App Staging هم‌زمان با درخواست‌های Mongo | CPU، Throttle، تاخیر | Throttle طبق سقف؛ Mongo سالم | تاخیر شدید Mongo | توقف بار |
| T7 | Healthcheck و Restart | Staging | Kill کنترل‌شده Process اصلی | Health، زمان بازگشت | بازگشت خودکار | بدون بازگشت | Recreate Staging |

هر آزمون باید مصرف میزبان (`free`، PSI) و Production را هم در طول اجرا زیر نظر بگیرد تا اثر جانبی دیده شود.

---

## ۱۲. مقادیر پیشنهادی و ملاحظات

**پیشنهاد اولیه (تأییدنشده؛ اعمال‌نشده):**

```yaml
app:
  mem_limit: 1536m
  memswap_limit: 1536m
  cpus: "3.0"
  pids_limit: 512
```

دلیل‌ها: بخش ۹. بنیان آن بودجه رزرو است، نه اندازه‌گیری زیر بار.

**پیش از اعمال:**
1. مالک درباره سیاست Swap (`memswap_limit`) تصمیم بگیرد.
2. بودجه کل RAM با احتساب Mongo بومی پروژه دیگر بازبینی شود (NOT VERIFIED).
3. آزمون‌های بخش ۱۱ در Staging اجرا شود.
4. مقدار نهایی بعد از آزمون بار Phase 12 تعیین شود.
5. اعمال محدودیت‌ها یک اقدام مستقل با تأیید صریح مالک است.

---

## ۱۳. محدودیت‌های شواهد، پرسش‌های باز و وضعیت نهایی F2

### محدودیت‌های شواهد

- فقط یک Snapshot (2026-12-10T21:27 UTC). بار سنگین دیده نشده. **Snapshot ظرفیت زیر بار را ثابت نمی‌کند.**
- هیچ تست فشار، k6/autocannon، Upload تصویر بزرگ یا OOM عمدی اجرا نشده (NOT TESTED).
- نبود OOM در 250 ورودی اخیر Journal، تاریخچه کامل را نمی‌پوشاند (NOT VERIFIED).
- Compose و لیبل‌های Staging شناسایی نشد (NOT VERIFIED).
- مقدار `MONGO_MEM_LIMIT` در Compose Mongo دیده نشد؛ فقط Runtime دیده شد.
- Mongo بومی پروژه دیگر، `ps aux` و سیاست Restart در شواهد نیست (NOT VERIFIED).
- مصرف Staging همزمان با Production در بار واقعی نامشخص است.

### خلاصه وضعیت یافته‌ها

| یافته | برچسب |
|---|---|
| ظرفیت میزبان (RAM، CPU، Swap، دیسک) | VERIFIED |
| `docker stats` در لحظه Snapshot | VERIFIED |
| مقدارهای Runtime پنج کانتینر | VERIFIED |
| منشأ Compose سه کانتینر Production | VERIFIED |
| نبود محدودیت RAM/CPU/PID برای `storefront-app` | **VERIFIED** |
| سقف‌های Staging App (1 GiB، 1.5 CPU، 512 PID) | VERIFIED |
| منشأ Compose کانتینرهای Staging | NOT VERIFIED |
| مقدار پیشنهادی 1536 MiB / 3 CPU / 512 PID | INFERRED، تأییدنشده |
| کفایت پیشنهاد زیر بار واقعی | NOT VERIFIED |
| تست فشار و رفتار OOM | NOT TESTED |
| نبود OOM در کل تاریخچه سرور | NOT VERIFIED |

### وضعیت نهایی

- **وضعیت ارزیابی (قالب PASS / PARTIAL / NOT VERIFIED): PARTIAL.** شواهد Runtime و Compose Production کامل است. شواهد Staging Compose، Mongo بومی، تاریخچه OOM و هر آزمون فشار ناقص است.
- **نتیجه الزام F2 (جمع‌بندی مالک): FAIL.** `storefront-app` در Production محدودیت منابع ندارد. وجود محدودیت روی Staging، الزام Production را برآورده نمی‌کند.

**Phase 9 با این گزارش کامل اعلام نمی‌شود.** F3 و Phase 10 شروع نشده‌اند و به تأیید جداگانه مالک نیاز دارند. هیچ تغییری در VPS، Docker، Compose، کانتینرها یا مخزن Storefront انجام نشده است.

متغیر احراز هویت (خالی در مستند): `GITHUB_REPORTS_TOKEN=`
