# تحویل رسانه از دیسک VPS

تاریخ: 2026-12-22 | Branch: `docker-migration` | Commit: `9bd24d1`

## انجام شد
- Volume رسانه در Compose. Nginx فقط `public` را ro می‌بیند. Staging پوشه جدا دارد.
- Virtual Host رسانه؛ فقط با `MEDIA_DOMAIN` / `MEDIA_STAGING_DOMAIN` در `edge.env`.
- Job روزانه پاک‌سازی `trash` (نصب خودکار ندارد).
- محافظ دیسک `MEDIA_MIN_FREE_MB` (پیش‌فرض 10240).

## VERIFIED
- CI روی `9bd24d1` سبز (شامل تست واقعی Nginx رسانه).
- محلی: Lint، Typecheck، Test (۱۱۸۷ موفق، ۳ Skip)، Build.

## NOT VERIFIED
- اجرا روی VPS: Mount و مالکیت پوشه، DNS، Certificate، `media-purge.sh`، `/_next/image`، Upload واقعی.

## باقی‌مانده
- Restore کامل تصاویر، Mirror روی ParsPack، Orphan report برای دیسک.
