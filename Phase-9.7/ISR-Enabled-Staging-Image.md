# Phase 9.7 — Image Staging با `isrFlushToDisk=true` صریح

تاریخ: ۱۲ دسامبر ۲۰۲۶ | Repository: `mohamadpersboy/storefront`، شاخه `docker-migration`
برچسب‌ها: `VERIFIED` · `INFERRED` · `NOT VERIFIED` · `NOT TESTED`

**وضعیت نهایی: IMAGE PREPARED — VPS RUNTIME TEST NOT PERFORMED.**

---

## ۱. مشخصات دقیق

| مورد | مقدار | برچسب |
|---|---|---|
| Git commit SHA | `1a27ef3efc05aa7ad8d626f8ee5bb9082266d9f0` | VERIFIED (`git rev-parse`، برابر `origin/docker-migration`) |
| Image Tag | `ghcr.io/mohamadpersboy/storefront:staging-isr1-1a27ef3efc05aa7ad8d626f8ee5bb9082266d9f0` | VERIFIED (Annotation Workflow) |
| Image Digest | `ghcr.io/mohamadpersboy/storefront@sha256:f8dee0f81f140d63e30afc65d3bff966c1c09d72b395f434181032950b26526f` | VERIFIED (Annotation Workflow) |
| اندازه Image | 113 MB | VERIFIED (Annotation Workflow) |
| نسخه Next.js | 16.4.6 (بدون تغییر) | VERIFIED (`require('next/package.json')`) |
| `isrFlushToDisk` مؤثر (Build محلی با `ISR_FLUSH_TO_DISK=1`) | `true` | VERIFIED (`required-server-files.json`) |
| `isrFlushToDisk` مؤثر (داخل Image در CI) | `true` | VERIFIED (گام «Assert» در Workflow موفق شد؛ شرط `v === true`) |
| Tag قبلی `staging-isr0-*` و Tag Production | دست‌نخورده؛ Tag جدید یکتا و شامل SHA کامل است؛ گام «Refuse to overwrite» موفق شد | VERIFIED |

## ۲. فایل‌های تغییرکرده و دلیل

| فایل | تغییر | دلیل |
|---|---|---|
| `next.config.ts` | با `ISR_FLUSH_TO_DISK=1` در زمان Build، `experimental.isrFlushToDisk: true` صریح نوشته می‌شود | تنها تغییر کد برنامه |
| `src/config/__tests__/isr-flush-config.test.ts` | تست ۳ به‌روز شد (مقدار نامعتبر چیزی عوض نمی‌کند)؛ تست‌های ۵ و ۶ اضافه شدند | پوشش رفتار جدید و اثبات نبودن اثر روی Production |
| `.github/workflows/staging-image-isr1.yml` (جدید) | Workflow مستقل: Build با `ISR_FLUSH_TO_DISK=1`، Assert، Trivy، `runtime-smoke.sh`، Smoke با Mountهای معماری A، رد بازنویسی Tag، Push، ثبت Digest | Image مجزا با Tag `staging-isr1-<sha>` و Cache مستقل |
| `scripts/ci/readonly-smoke-isr1.sh` (جدید) | اجرای Image با `--read-only` + `tmpfs` روی `/tmp` و `/app/.next/server/route-cache` + Volume روی `/app/.next/cache/images` | Smoke در سطح CI |
| `CLAUDE.md` | یادداشت کوتاه Phase 9.7 | ثبت تصمیم دائمی (مکانیزم `ISR_FLUSH_TO_DISK=1`) |

دست‌نخورده: `Dockerfile` (ARG از قبل وجود داشت)، `docker-compose.prod.yml`، `docker-compose.staging.yml`، `staging-image.yml` (isr0)، `readonly-smoke.sh`، دیتابیس، Auth، FTP، Nginx، DNS، SSL، `maximumDiskCacheSize`، منطق کسب‌وکار.

## ۳. آیا تغییر فقط به Image Staging محدود است؟

**بله.**
- بدون `ISR_FLUSH_TO_DISK=1` هیچ کلیدی اضافه نمی‌شود. `VERIFIED` (تست‌ها).
- دو Build واقعی محلی (بدون متغیر و با `=1`): `required-server-files.json` در همه کلیدها یکسان بود، **صفر تفاوت**، و هر دو `isrFlushToDisk=true` داشتند. پس Image Production از نظر Config مؤثر تغییر نمی‌کند. `VERIFIED`.
- `ci.yml` بدون Build Arg کار می‌کند و Tag Production همچنان `<sha>` است. `VERIFIED` (فایل‌ها).
- توجه: چون مقدار پیش‌فرض Next هم `true` است، این Image از نظر رفتار با Production برابر است؛ فرق آن صریح‌بودن مقدار، Tag جدا و Pipeline جدا است. `INFERRED` از شواهد بالا.

## ۴. نتیجه Gateها

محلی (Node v22.23.5؛ پروژه Node 24 می‌خواهد، پس این محدودیت است):

| Gate | نتیجه | برچسب |
|---|---|---|
| Lint | موفق (rc=0) | VERIFIED |
| Typecheck | موفق (rc=0) | VERIFIED |
| Test | **1167 passed، 3 skipped** (1170 کل)؛ 135 فایل passed، 1 فایل skipped (136) | VERIFIED |
| Build (بدون متغیر، `DOCKER_BUILD=1`) | موفق، `standalone` ساخته شد | VERIFIED |
| Build (`ISR_FLUSH_TO_DISK=1`) | موفق، `isrFlushToDisk=true` | VERIFIED |

سه Test Skip‌شده همان تست‌های `get-or-create-cart.integration.test.ts` هستند که فقط با Mongo واقعی اجرا می‌شوند؛ در CI روی Replica Set واقعی اجرا می‌شوند.

CI روی commit `1a27ef3` (Workflow‌های `CI (migration)` و `Staging image (Phase 9.7 …)`): همه Jobها `success`:
- `CI (migration)`: quality، integration، edge، mongo-compose، image. `VERIFIED`.
- Staging isr1: Build، Assert، Trivy (صفر HIGH/CRITICAL و Secret)، Runtime smoke، Read-only smoke، رد بازنویسی Tag، Push. `VERIFIED`.

## ۵. سلامت پیاده‌سازی F3 و Compose

- `Dockerfile`، `docker-compose.prod.yml` و `docker-compose.staging.yml` در این Commit تغییر نکردند (فقط فایل‌های بخش ۲ تغییر کردند). `VERIFIED` (`git diff --stat`).
- پس Volume `storefront_next_image_cache` و سرویس `app-cache-init` و `maximumDiskCacheSize` همان‌طور مانده‌اند. `VERIFIED`.

## ۶. محدودیت‌ها و ریسک‌ها

1. هیچ Docker محلی در محیط کار نبود؛ Build Docker، Trivy و Smokeها فقط در GitHub Actions اجرا شدند. Build محلی `next build` روی Node 22 بود.
2. `readonly-smoke-isr1.sh` فقط بالا آمدن و `/api/health` را بررسی می‌کند. `/api/health` ISR را فعال نمی‌کند؛ پس **نوشتن واقعی ISR روی `tmpfs` اثبات نشده است**. `NOT TESTED`.
3. `/tmp` و رفتار `sharp`/libvips با Mountهای معماری A: `NOT VERIFIED`.
4. نوشتن کش تصاویر در Volume با `read_only` و `isrFlushToDisk=true` روی VPS: `NOT TESTED`.
5. اندازه `tmpfs` برای `route-cache`، رفتار Restart/Recreate با آن، و `maximumDiskCacheSize` (هنوز تنظیم‌نشده): `NOT TESTED` / تصمیم باز.
6. هشدار Docker BuildKit `SecretsUsedInArgOrEnv` برای مقدارهای ساختگی `build-dummy` در Stage Build (قدیمی، فقط در Builder Stage؛ در Runner Stage کپی نمی‌شود). Trivy Secret پیدا نکرد. `VERIFIED`.
7. این Image روی VPS اجرا یا Deploy نشده است. Production و Staging VPS دست‌نخورده‌اند.

## ۷. نکته برای تست VPS (فقط اطلاع؛ اجرا نشد)

Tag مورد استفاده برای Staging: `staging-isr1-1a27ef3efc05aa7ad8d626f8ee5bb9082266d9f0` (یا Digest بالا). این Tag با `IMAGE_TAG` فعلی `docker-compose.staging.yml` سازگار است، اما آن Compose هنوز `tmpfs` روی `route-cache` و Volume کش تصاویر ندارد؛ این Mountها باید در Compose تست جداگانه اضافه شوند (خارج از این Phase).

## ۸. وضعیت Git

- Commit برنامه: `1a27ef3` روی `docker-migration`، Push موفق. `main` دست نخورد. ایمیل Commit: `persboy.dev@gmail.com`.
- بررسی Secret روی فایل‌های تغییرکرده قبل از Push: چیزی پیدا نشد.

**IMAGE PREPARED — VPS RUNTIME TEST NOT PERFORMED.**
