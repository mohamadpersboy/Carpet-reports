# انتقال رسانه سایت اصلی VPS به دیسک

تاریخ: 2026-12-23 | Image: `441323e` | منبع شواهد: خروجی دستورهای مالک روی VPS

## VERIFIED
- DNS و Certificate دامنه `media.saghatchi.ir` روی VPS (اعتبار تا 2027-03-22).
- `storefront-app` سالم با Image جدید.
- آپلود لوگوی برند؛ بعد از حذف، فایل در `media/trash/brands/`.

## رفع‌شده
- ورود با OTP خطا می‌داد: کلید sms.ir در تنظیمات سایت اصلی نامعتبر بود (401). مقدار درست جایگزین شد.

## NOT VERIFIED
- `/_next/image` روی دامنه Production.
- Timer پاک‌سازی `trash`.
- Backup خودکار Production.

## باقی‌مانده
- حذف `FTP_*` از تنظیمات سایت، سپس لغو هاست دانلود.
