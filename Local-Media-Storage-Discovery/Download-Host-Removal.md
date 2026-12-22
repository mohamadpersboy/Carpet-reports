# حذف هاست دانلود از پروژه

تاریخ: 2026-12-22 | Branch: `docker-migration` | Commit: `124899e`

## انجام شد
- کد FTP و پکیج `basic-ftp` حذف شدند. تصاویر فقط روی دیسک VPS.
- `FTP_PUBLIC_BASE_URL` به `MEDIA_PUBLIC_BASE_URL` تغییر کرد.
- Backup تصاویر به فضای ابری ParsPack و Google Drive؛ هرکدام Manifest خود را دارد.
- فرمان `images-restore` با بررسی اندازه و SHA-256.
- Orphan report برای دیسک (انتقال به `trash`).
- مستندات و `docs/MEDIA-VPS-RUNBOOK.md`.

## VERIFIED (محلی)
- Lint، Typecheck، Test (۱۱۷۳ موفق، ۳ Skip)، Build.
- تست Backup: ۱۳۳ تست، ۱ Skip، با مقصدهای ساختگی.
- تست Nginx رسانه.

## NOT VERIFIED
- CI روی `124899e`.
- Staging و Production با این Commit.
- Backup و Restore واقعی تصاویر.
- `media-orphans.mjs` روی داده واقعی.
