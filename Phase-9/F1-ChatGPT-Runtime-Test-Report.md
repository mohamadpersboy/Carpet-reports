# F1 — گزارش مستقل Runtime Test روی VPS (اجراشده با راهنمایی ChatGPT)

## منبع و محدودیت این گزارش

- این تست‌ها را مالک پروژه روی VPS واقعی و با راهنمایی ChatGPT اجرا کرده است. **Claude هیچ دستوری روی VPS اجرا نکرده و این گزارش را فقط مستند کرده است.**
- Claude خروجی خام ترمینال را ندیده است. فقط خلاصه و خطوط نقل‌شده‌ای را دارد که مالک ارائه داده. عددها و رشته‌ها عیناً از همان متن آمده‌اند.
- این گزارش بدون تفسیر Claude است. تحلیل‌ها و مقایسه با گزارش‌های دیگر فقط در `F1-Final-Combined-Report.md` آمده و آن‌جا برچسب «تحلیل Claude» دارد.
- هیچ Secret، رمز یا Token در این گزارش نیست.
- **مرز با CI:** این گزارش فقط شواهد VPS است. نتیجه‌ی CI (از جمله Run `48506574285` برای `05c54e6`: https://github.com/mohamadpersboy/storefront/actions/runs/48506574285) در `F1-Final-Combined-Report.md` بخش A.۴ آمده و جایگزین هیچ‌کدام از این تست‌های Runtime نیست.

## اطلاعات اجرا

| مورد | مقدار |
|---|---|
| تاریخ اجرا | 2026-12-10 |
| Repository | `mohamadpersboy/storefront` |
| Branch | `docker-migration` |
| Commit کد روی VPS | `05c54e6678fafaf6b2a70af91ed72786bd781f39` |
| Image اجراشده | `ghcr.io/mohamadpersboy/storefront:staging-isr0-b5ba019872cdc2277172bf1cbcf3b40ee2b4fa15` |
| مسیر Staging | `/opt/storefront-staging` |
| کانتینرها | `staging-app`، `staging-mongo` |
| Database | `carpet_staging` |
| Replica Set | `rs0` |
| کاربر برنامه در Mongo | `stg_app` |
| پورت محلی | `127.0.0.1:3100` |

## A. ایزولاسیون و راه‌اندازی MongoDB

- Staging Compose، شبکه و Volume مستقل دارد.
- دیتابیس Staging از دیتابیس Production جداست.
- MongoDB با Replica Set `rs0` اجرا شد و احراز هویت فعال است.
- Replica Set به `PRIMARY` رسید.
- کاربرهای `stg_root`، `stg_app` و `stg_backup` ساخته شدند و دیتابیس `carpet_staging` وجود دارد.
- کانتینر Mongo دارای `read_only: true` است.
- Healthcheck بعد از Bootstrap موفق شد.

## B. تنظیمات امنیتی و Runtime اپلیکیشن

خروجی Docker inspect (عین متن ارائه‌شده):

```
Status=running | Health=healthy | ReadOnly=true | Memory=1073741824 | NanoCPUs=1500000000 | PidsLimit=512
```

یعنی: App فعال و Healthy، فایل‌سیستم ریشه فقط‌خواندنی، حافظه ۱ GiB، CPU برابر ۱٫۵، PID برابر ۵۱۲.

تنظیم ISR از داخل Image: `isrFlushToDisk = false` (دقیقاً `false`).

## C. اتصال دیتابیس

از داخل کانتینر App:

- Mongo host: `mongo`
- Database: `/carpet_staging`
- Replica set: `rs0`
- Authentication configured: `true`

احراز هویت Root روی MongoDB: Replica set `rs0`، Primary برابر `true`، Database برابر `carpet_staging`.

اتصال واقعی اپلیکیشن با Mongoose و کاربر `MONGODB_URI`:

```
Mongo ping: OK
Connected DB: carpet_staging
```

این تست بعد از بازیابی MongoDB هم تکرار شد و دوباره موفق بود.

## D. HTTP و ISR

- صفحه اصلی: HTTP `200`، زمان پاسخ حدود `0.051s`، `x-nextjs-prerender: 1`، و `x-nextjs-cache: HIT` در یکی از درخواست‌ها.
- پنج درخواست متوالی: `STALE → HIT → HIT → HIT → HIT`. همه HTTP 200.

## E. Restart اپلیکیشن

`staging-app` Restart شد. بعد از آن: `Status=running`، `Health=healthy`، `ReadOnly=true`.

سه درخواست متوالی بعد از Restart: `STALE → HIT → HIT`. هر سه HTTP 200.

این نتیجه نشان می‌دهد سرویس بعد از Restart سالم ماند و صفحه قابل ارائه بود. **این تست به‌تنهایی بازسازی کامل Cache از صفر را اثبات نمی‌کند.**

## F. قطع MongoDB

درخواست مرجع قبل از قطع: `HTTP 200 | x-nextjs-cache: STALE | x-nextjs-prerender: 1`.

سپس فقط `staging-mongo` متوقف شد. سه درخواست به صفحه اصلی در زمان قطع:

| درخواست | HTTP | Cache |
|---|---|---|
| 1 | 200 | HIT |
| 2 | 200 | HIT |
| 3 | 200 | HIT |

در هر سه: `x-nextjs-prerender: 1`. پس صفحه اصلی Prerenderشده هنگام قطع MongoDB همچنان قابل ارائه بود.

**محدودیت مهم:** این آزمایش فقط صفحه اصلی Cacheشده را پوشش داد. صفحات یا APIهایی که هنگام درخواست به Query تازه MongoDB نیاز دارند در زمان قطع تست نشدند. این تست ثابت نمی‌کند محتوای تازه در زمان قطع دیتابیس قابل تولید است.

## G. بازیابی MongoDB

`staging-mongo` دوباره Start شد: `Status=running | Health=healthy`. سپس اتصال واقعی اپلیکیشن:

```
Mongo ping: OK
Connected DB: carpet_staging
```

## H. وضعیت نهایی

```
/staging-app   | Status=running | Health=healthy
/staging-mongo | Status=running | Health=healthy
```

## جدول نتیجه

| تست | نتیجه |
|---|---|
| Staging Mongo isolation | PASS |
| Mongo Replica Set / PRIMARY | PASS |
| Mongo authentication | PASS |
| Application connection using `stg_app` | PASS |
| App read-only root filesystem | PASS |
| Mongo read-only root filesystem | PASS |
| ISR flush-to-disk disabled (`isrFlushToDisk=false`) | PASS |
| HTTP 200 | PASS |
| Sequential cache behavior | PASS |
| App restart and health recovery | PASS |
| Cached homepage during Mongo outage | PASS |
| Mongo restart and health recovery | PASS |
| App reconnect after Mongo recovery | PASS |
| Dynamic DB-dependent pages during outage | NOT TESTED |
| Fresh ISR regeneration while Mongo is unavailable | NOT VERIFIED |

## محدودیت‌ها (از مالک)

- صفحات نیازمند Query تازه MongoDB هنگام قطع تست نشدند.
- تولید محتوای تازه ISR هنگام قطع دیتابیس اثبات نشده است.
- Restart ثابت نمی‌کند Cache از صفر بازسازی شده است.
