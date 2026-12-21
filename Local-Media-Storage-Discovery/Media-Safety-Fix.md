# رفع دو باگ ایمنی رسانه

تاریخ: 2026-12-22 | Branch: `docker-migration` | Commit: `b8a6f6e`

## اصلاح‌ها
1. Review حذف‌شده دیگر ارجاع حساب نمی‌شود. تصویرش دوباره پاک می‌شود.
2. سرور `FTP_PUBLIC_BASE_URL` را در Runtime می‌خواند. Imageهای Staging با آدرس `/staging` Build می‌شوند.
3. `CLAUDE.md` به‌روز شد.

## شواهد
- هر دو باگ اول با تست بازتولید شدند (۲ شکست)، بعد اصلاح شدند.
- محلی: Lint (بدون Error، با Warning)، Typecheck، Test (۱۱۸۲ موفق، ۳ Skip)، Build موفق. Node محلی 22 بود.
- CI: اجرای `CI (migration)` و دو Workflow ساخت Image Staging موفق.

## NOT VERIFIED
- Upload و حذف واقعی روی Staging یا VPS. Deploy انجام نشد.

## باز
- بررسی ارجاع اتمیک نیست. `trash` سی‌روزه در مرحله Adapter.
- `bk/images.py` هنوز Keyهای Review حذف‌شده را در Manifest می‌آورد. نتیجه احتمالی: دانلود 404 و وضعیت PARTIAL. از کد دیده شد؛ اجرا نشد.
