# Adapter رسانه و Driver دیسک

تاریخ: 2026-12-22 | Branch: `docker-migration` | Commit نهایی: `fd6fc35`

## انجام شد
- `MEDIA_DRIVER=ftp|local` (پیش‌فرض `ftp`). `local` به Volume موجود نیاز دارد.
- حذف در حالت `local` به `trash` می‌رود. `scripts/ops/media-purge-trash.mjs` فایل‌های ۳۰روزه را پاک می‌کند (پیش‌فرض Dry-run).
- Manifest Backup دیگر Review حذف‌شده را نمی‌آورد. `bk/images.py` و `docker-broker.py` باید روی VPS با هم به‌روز شوند.

## Commitها
- `ac6941b` قابلیت اصلی.
- `f1d97a6` اصلاح تست Backup؛ حذف `.pyc`های اشتباهاً Commit‌شده (در History مانده‌اند).
- `fd6fc35` رفع خطای Build داخل Docker (Import از `scripts`).

## VERIFIED
- CI روی `fd6fc35`: quality، integration، mongo-compose، backup-local، edge، image همه موفق.

## NOT VERIFIED
- Upload و حذف با `local` روی Staging یا VPS. Deploy انجام نشد.

## باقی‌مانده (قبل از فعال‌کردن `local`)
- Volume در Compose و Virtual Host رسانه در Nginx (با Staging جدا).
- Timer پاک‌سازی. اسکریپت داخل Image نیست و باید Mount شود.
- محافظ فضای دیسک، Orphan report برای دیسک، Mirror و Restore کامل تصاویر.
