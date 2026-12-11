# Phase 9 — F3: Persistent Next.js Image Cache — گزارش پیاده‌سازی

**وضعیت: PASS (تست ایزوله Staging روی VPS) — با دو مورد NOT VERIFIED باقی‌مانده.**
Commit: `d6537f9` روی `docker-migration`. به `main` و Production دست نخورده.

## فایل‌های تغییرکرده
- `docker-compose.prod.yml` (سرویس `app-cache-init`، Mount، Volume)
- `.github/workflows/ci.yml` (یک Step در Job `image`)
- `scripts/ci/image-cache-static-test.sh` (جدید)
- `scripts/ci/image-cache-volume-test.sh` (جدید)
- `CLAUDE.md` (بخش F3)
- Dockerfile، Nginx، DNS، FTP، SSL، DB و `next.config.ts`: بدون تغییر.

## شواهد کد (Next 16.4.6)
- مسیر Cache: `/app/.next/cache/images`.
- Cache دیسکی فقط با `isrFlushToDisk=true` و `maximumDiskCacheSize!==0` و بدون Custom Cache Handler فعال است.
- کلید Cache شامل Build ID نیست؛ بعد از Deploy معتبر می‌ماند.
- پیش‌فرض سقف Cache = ۵۰٪ فضای آزاد دیسک (LRU).

## طراحی Volume و تضمین مالکیت
- Volume نام‌دار `storefront_next_image_cache` فقط روی `/app/.next/cache/images`. `.next` و `.next/cache` Mount نمی‌شوند؛ ISR (`server/route-cache`) و Build Artifact دست نمی‌خورند.
- مشکل: Image این پوشه را ندارد؛ Volume جدید `root:root` است و مالکیت از Image کپی نمی‌شود.
- راه‌حل فقط در Compose: سرویس `app-cache-init` با همان Image/Tag، `user 0:0`، **فقط `CAP_CHOWN`**، `network_mode: none`، `read_only`، دستور `chown 1001:1001 /cache` (غیربازگشتی، Idempotent). `app` با `depends_on: service_completed_successfully` منتظر آن می‌ماند.
- Deploy/Rollback: `deploy.sh` همچنان `up -d app` اجرا می‌کند؛ Init خودکار با همان Tag (حتی در Rollback) اجرا می‌شود. هیچ اسکریپتی Volume حذف نمی‌کند (تست استاتیک). با F1-A (`read_only` برای app) هم Mount سازگار است.

## تست‌ها
| تست | نتیجه |
|---|---|
| ESLint | PASS |
| Typecheck | PASS |
| Vitest | PASS — ۱۱۶۵ موفق، ۳ Skip شناخته‌شده |
| Build (`DOCKER_BUILD=1`, Node 22 محلی) | PASS |
| `image-cache-static-test.sh` | PASS — ۹/۹ (محلی) |
| CI کامل Commit `d6537f9` | همه Jobها سبز: quality، integration، mongo-compose، edge، image |
| Step «F3 image-cache volume» در CI (Image واقعی، ۹ استاتیک + ۱۵ Runtime) | PASS (Step موفق؛ متن لاگ دریافت نشد) |

پوشش `image-cache-volume-test.sh`: Image پوشه ندارد؛ Volume خام `0:0` و uid 1001 نمی‌تواند بنویسد؛ Init با CAP_CHOWN و Idempotent؛ مالکیت 1001:1001؛ MISS→HIT؛ فایل‌ها 1001؛ فقط یک Mount؛ `server/app` و `static` سالم؛ **Recreate کانتینر → HIT بدون بازنویسی فایل‌ها**؛ کنترل بدون Volume → MISS بعد از Recreate.
تصویر آزمون: فایل محلی `public/images/...` (نه ParsPack).

## VERIFIED
- منطق Next درباره مسیر/شرط/LRU (خواندن کد).
- Compose معتبر در CI (`docker compose config`).
- Runtime روی Image واقعی در **GitHub CI** (Docker، Mongo/ParsPack ندارد).

## NOT VERIFIED
- اجرا روی Staging/VPS (Mirror آروان، دیسک واقعی).
- Rollback واقعی با Volume موجود و دو Tag متفاوت.
- Optimizer با تصاویر واقعی `media.saghatchi.ir`.
- متن کامل لاگ F3 در CI.

## ریسک‌ها / تصمیم‌های لازم از مالک
1. **سقف Cache:** پیش‌فرض تا ~۳۷ GB از ۸۹ GB. پیشنهاد: `images.maximumDiskCacheSize = 1_000_000_000` در `next.config.ts` (تغییر انجام نشد، منتظر تأیید).
2. **تعارض F1-B:** `isrFlushToDisk=false` کل Cache دیسکی تصاویر را خاموش می‌کند؛ F3 با Image F1-B بی‌اثر است. یکی از دو مسیر لازم است: F1-A (فقط app `read_only`، ISR با tmpfs) یا Custom Cache Handler.
3. Volume با `docker compose down -v` پاک می‌شود؛ پاک‌شدن فقط Cache را از دست می‌دهد (بازسازی‌پذیر).

## دستورات پیشنهادی برای Staging (اجرا توسط مالک)
```bash
# 1) تست ایزوله با Image همین Commit (بدون لمس Production)؛ روی VPS:
IMG=ghcr.io/mohamadpersboy/storefront:d6537f9<ادامه SHA کامل>
git -C /opt/storefront/repo fetch && git -C /opt/storefront/repo checkout docker-migration && git -C /opt/storefront/repo pull
docker pull $IMG
PORT=3197 bash /opt/storefront/repo/scripts/ci/image-cache-volume-test.sh $IMG
# (Volume/کانتینر موقت با پیشوند imgcache<pid> می‌سازد و خودش پاک می‌کند؛ Production دست نمی‌خورد)
```
اجرای `update.sh` روی Production تا تأیید جداگانه مالک انجام نشود.

> تا موفقیت Staging، F3 را PASS اعلام نکنید.

## نتیجه آزمایش Staging (اجرا توسط مالک روی VPS)
- Image: `ghcr.io/mohamadpersboy/storefront:d6537f9cd7bd99a4b5419be0d60bb0ba7ea0f4a6`، Branch `docker-migration` (Fast-forward از `05c54e6`).
- `image-cache-volume-test.sh`: **PASS=16 FAIL=0** (بررسی‌های ۰۰ تا ۱۵؛ تعداد درست ۱۶ است، نه ۱۵).
- اثبات‌شده: Volume خام root است و uid 1001 نمی‌نویسد؛ Init با CAP_CHOWN مالکیت 1001:1001 می‌دهد و Idempotent است؛ MISS→HIT؛ بعد از Recreate اولین درخواست HIT و فایل‌ها بدون تغییر؛ بدون Volume بعد از Recreate MISS؛ فقط `/app/.next/cache/images` Mount شده و `server/app` و `static` سالم‌اند.
- Production در این آزمایش دست نخورد.

## NOT VERIFIED (باقی‌مانده)
1. `docker compose up -d app` واقعی روی Production (ترتیب `app-cache-init` → `app`)؛ تست، پرچم‌های Init را شبیه‌سازی کرد نه خود Compose را.
2. Rollback واقعی با Volume موجود و دو Tag متفاوت؛ Optimizer با تصاویر واقعی ParsPack.

## تصمیم‌های باز
سقف `maximumDiskCacheSize` (پیشنهاد ۱ GB) و تعارض F1-B با F3 (بخش بالا).
