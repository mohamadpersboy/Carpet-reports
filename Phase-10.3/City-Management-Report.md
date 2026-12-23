# گزارش: مدیریت شهرها و Import گروهی

- **Repository:** `mohamadpersboy/storefront`، Branch: `main`، Commit: `dd6368c87cf6581d4823d2ca3ce881e332162c50`
- **صفحه:** `/dashboard/settings/provinces-cities`

## رفتار

| عمل | قانون |
|---|---|
| استان | ثابت و فقط خواندنی |
| افزودن شهر | کد خودکار `C-0001`؛ نام تکراری در یک استان رد می‌شود |
| ویرایش نام | آدرس‌های ذخیره‌شده همان استان در همان Transaction به‌روز می‌شوند؛ سفارش‌ها نه |
| غیرفعال | از فرم آدرس مشتری حذف می‌شود؛ Import بعدی آن را فعال نمی‌کند |
| حذف | فقط شهر دستی که در هیچ آدرس یا سفارشی نیست |
| Import | ثبت گروهی؛ نام ویرایش‌شده دستی حفظ می‌شود |

## شواهد

- Lint، Typecheck، Build: PASS
- Unit: 976 PASS، 3 Skip
- Integration (MongoDB 9.0.9 محلی، Replica Set): 38 PASS، شامل 6 تست جدید
- Chrome با فایل واقعی: 31 استان و 1459 شهر، حدود 1 ثانیه (محلی)؛ افزودن، نام تکراری، ویرایش، غیرفعال، Import دوباره و حذف PASS
- دسترسی: کارمند فقط مشاهده (ثبت = 403)، بدون ورود = 401

## NOT VERIFIED

- افزودن، ویرایش، غیرفعال و حذف شهر روی سایت اصلی؛ تعداد شهرهای ثبت‌شده

## ادغام در `docker-migration` (2026-12-23)

- Commit: `9297fb5178fafa7487d127c308a04ed7bb15f5e6`؛ سه Conflict حل شد. `main` تغییری نکرد.
- Import در این Branch فقط `.xlsx` می‌پذیرد (`exceljs`).
- Lint (صفر خطا)، Typecheck، Build: PASS
- Unit: 1181 PASS، 3 Skip — Integration (MongoDB 9.0.9 محلی): 58 PASS
- تست صفحه در Chrome با فایل واقعی: PASS
- CI روی `9297fb5` به‌خاطر اشغال بودن پورت 443 در Runner شکست خورد؛ تست در `76ab878` اصلاح شد و CI سبز شد (تأیید مالک).

## Deploy روی VPS (2026-12-23، خروجی از مالک)

- Staging (`staging-isr1-e1b4263`): شروع و Restart سالم، صفحه‌ها `200`، `readonly=true`، صفر خطای نوشتن.
- سایت اصلی: `76ab878`، `deploy: OK`، `healthy`، `readonly=true`، `mem=1536m`، صفر خطای نوشتن.
- `/api/v1/cities/manage` بدون ورود: `401`. تعداد استان: 31.
- اصلاح گزارش قبلی: تنظیمات F1/F2 از قبل با `e1b4263` روی سایت اصلی بود؛ هشدار «Deploy نشده» بر اساس متن قدیمی `CLAUDE.md` بود.
