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

- اجرا روی دیتابیس Production
- اجرا روی VPS

## ادغام در `docker-migration` (2026-12-23)

- Commit: `9297fb5178fafa7487d127c308a04ed7bb15f5e6`؛ سه Conflict حل شد. `main` تغییری نکرد.
- Import در این Branch فقط `.xlsx` می‌پذیرد (`exceljs`).
- Lint (صفر خطا)، Typecheck، Build: PASS
- Unit: 1181 PASS، 3 Skip — Integration (MongoDB 9.0.9 محلی): 58 PASS
- تست صفحه در Chrome با فایل واقعی: PASS
- **NOT VERIFIED:** نتیجه CI و انتشار Image در GHCR (از محیط Claude قابل مشاهده نبود)

## خطر قبل از Deploy

`update.sh` همراه این تغییر، مقاوم‌سازی F1/F2 (Commit `e1b4263`: فایل‌سیستم read-only و محدودیت منابع) را هم Deploy می‌کند. طبق `CLAUDE.md` آن تغییر باید اول روی Staging تست شود. Rollback خودکار همان Compose جدید را استفاده می‌کند، پس مشکل Compose را برنمی‌گرداند.
