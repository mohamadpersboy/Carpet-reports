# تأیید رسانه دیسک روی Staging

تاریخ: 2026-12-22 | Image: `staging-isr0-7fde13a…` | منبع شواهد: خروجی دستورهای مالک روی VPS و تست او در مرورگر

## VERIFIED
- DNS و HTTPS دامنه `media-staging`؛ Timer تمدید Certificate فعال.
- App در پوشه رسانه می‌نویسد؛ مالک پوشه UID 1001.
- Nginx فایل را با `200` و Cache `immutable` تحویل می‌دهد. سایت اصلی `200`.
- `/_next/image` با `200 image/webp`.
- آپلود لوگوی برند از پنل؛ بعد از حذف برند، فایل در `trash/brands/`.

## NOT VERIFIED
- `media-purge.sh` و Timer پاک‌سازی.
- Uploaderهای محصول، دسته‌بندی، بنر، بانک، اعلان و نظر.
- Production.

## باقی‌مانده قبل از Production
- Restore کامل تصاویر، Mirror روی ParsPack، Orphan report برای دیسک.
