# Phase 10.3.1 — بازبینی امنیتی و سخت‌سازی Docker Broker

> وضعیت سند: بخش ۱ (تحلیل و طرح) **پیش از تغییر کد** ثبت شد؛ بخش‌های ۲ تا ۶ پس از پیاده‌سازی و تست.
> Base: Commit `385132c` روی `docker-migration`. هیچ تغییری روی VPS/Production، نصب یا فعال‌سازی Unit/Broker انجام نمی‌شود.

## ۱. تحلیل فنی و طرح اصلاح (پیش از کدنویسی)

### مسئله A — مقصد اتصال MongoDB آزاد است
- **وضعیت فعلی:** `stdin_ok()` فقط شکل URI را با Regex بررسی می‌کند (`host:port[,host:port…]`، هر `replicaSet`). هر Host/Port/Replica Set با شکل درست پذیرفته می‌شود.
- **علت ریشه‌ای:** اعتبارسنجی شکل‌محور است، نه مقصدمحور؛ Broker هیچ تصوری از Hostهای مجاز همان Environment ندارد. کاربر Backup (یا مهاجمی که آن را در اختیار دارد) می‌تواند Credential پایگاه‌داده را (که خودش در URI می‌گذارد) به Host دلخواه قابل‌دسترس از داخل Container بفرستد، یا Production را از Broker Staging هدف بگیرد اگر Container/شبکه اجازه دهد.
- **طرح:** Broker دو مقدار از Unit ریشه‌ای می‌گیرد: `BROKER_MONGO_HOSTS` و `BROKER_MONGO_RS` (نه از Client). URI با Parser واقعی (`urllib.parse`) تجزیه و **ساختاری** تطبیق داده می‌شود: scheme دقیقاً `mongodb`؛ Userinfo دقیقاً `user:password` با Percent-Encoding سخت‌گیرانه؛ مجموعه Hostها برابر مجموعه مجاز (بدون تکرار/اضافه/کم)؛ Port دقیق؛ مسیر دقیقاً `/admin` یا `/` بر اساس قالب؛ Query با Allowlist صریح (`replicaSet`، `authSource=admin`، `serverSelectionTimeoutMS=8000`) بدون کلید تکراری یا ناشناخته؛ `replicaSet` برابر `BROKER_MONGO_RS`؛ بدون Fragment؛ بدون IPv6/Hostname غیرمجاز (مقایسه دقیق رشته‌ای، حساس به حروف). مسیر Regex فقط برای استخراج لیترال JSON استفاده می‌شود و تصمیم نهایی با Parser است.
- **تفسیر Userinfo:** URIهای Backup ذاتاً Credential در Userinfo دارند (قالب 10.1.5). بنابراین «Userinfo رد شود» را چنین پیاده می‌کنم: Userinfo **مبهم** رد می‌شود (بیش از یک `@`/`:`، کاراکتر غیرمجاز، Encoding ناقص، خالی)، نه وجود Credential.
- **جداسازی Environment:** مقصد (Hosts+RS) در Unit هر Environment ثابت و تست ایستا تضمین می‌کند Production و Staging جفت‌های متفاوت دارند.

### مسئله B — Slow Client / DoS
- **وضعیت فعلی:** Header بایت‌به‌بایت با `read(1)` بدون Timeout؛ خواندن stdin بدون Deadline؛ نوشتن به Client بدون Timeout. هر اتصال ناقص یکی از ۴ اسلات `MaxConnections` را بی‌نهایت نگه می‌دارد.
- **علت ریشه‌ای:** I/O مسدودکننده بدون Deadline مطلق؛ Timeout اجرا (`BROKER_TIMEOUT_SECONDS`) فقط پس از شروع Docker فعال می‌شود.
- **طرح:** Deadline مطلق برای Header (`BROKER_HEADER_TIMEOUT_SECONDS`، پیش‌فرض ۵) و Deadline کل دریافت درخواست (`BROKER_REQUEST_DEADLINE_SECONDS`، پیش‌فرض ۳۰) با `recv` و زمان باقی‌مانده؛ سقف Header ۴ KiB و stdin ۱ MiB؛ Timeout ارسال به Client؛ در هر شکست قبل از Docker: Deny + بستن اتصال + خروج (هیچ فرایند فرزند/فایل موقت). Timeout دریافت مستقل از Timeout اجرا. Unit: `MaxConnections=4` حفظ، `TasksMax`، `MemoryMax`، و `TimeoutStartSec` هماهنگ.

### مسئله C — تست‌ها در CI نیستند
- **وضعیت فعلی:** Job `backup-local` فقط `test-backup-mongo.sh` را اجرا می‌کند؛ تست‌های 10.2/10.3 اجرا نمی‌شوند.
- **طرح:** همان Job (که `image` به آن وابسته است) توسعه می‌یابد: نصب `rclone` با نسخه و SHA-256 پین‌شده، `gnupg`/`shellcheck` از Ubuntu، سپس اجرای هر دو مجموعه تست؛ بدون Credential، بدون سرویس خارجی. اثبات اجرای واقعی: بررسی Run در GitHub Actions.

## ۲. آسیب‌پذیری‌ها، علت ریشه‌ای، اصلاح و تست

| # | آسیب‌پذیری | علت ریشه‌ای | اصلاح | تست |
|---|---|---|---|---|
| A | مقصد MongoDB آزاد (هر Host/Port/RS با شکل درست) | اعتبارسنجی فقط شکل‌محور؛ Broker مقصد مجاز را نمی‌دانست | `BROKER_MONGO_HOSTS`/`BROKER_MONGO_RS` از Unit ریشه‌ای؛ Parser واقعی `uri_ok()` با تطبیق دقیق Host/Port/RS/مسیر/Query-Allowlist | `test_broker_uri.py` (13 تست) |
| A2 | (یافته حین تست) Scheme بدون حساسیت به حروف: `MONGODB://` پذیرفته می‌شد | `urlsplit()` Scheme را کوچک می‌کند | بررسی متن خام `startswith("mongodb://")` | `UriParserTests.test_09` |
| A3 | (یافته حین تست) `uri_ok()` به‌تنهایی Host را قالب‌سنجی نمی‌کرد (IPv6 با Allowlist دستی می‌گذشت) | اتکا به `parse_hosts()` | قالب‌سنجی مستقل هر Host در `uri_ok()` | `UriParserTests.test_05` |
| B | Slow Client: Header/stdin بدون Deadline، اشغال دائم یکی از ۴ اسلات | `read(1)` مسدودکننده؛ Timeout فقط برای اجرای Docker | Deadline مطلق Header (5s) و کل درخواست (30s)، سقف Header/stdin، Timeout ارسال، Deny + بستن اتصال پیش از Docker | `test_broker_dos.py` (10 تست) |
| B2 | Environment Docker وابسته به پیش‌فرض‌های CLI | Environment حداقلی ولی Socket/Context/Config ثابت نبود | `DOCKER_HOST=unix:///var/run/docker.sock`، `DOCKER_CONTEXT=default`، `DOCKER_CONFIG` ناموجود، `HOME` ناموجود | `SlowClientTests.test_10` |
| C | تست‌های 10.2/10.3 در CI اجرا نمی‌شدند | Job `backup-local` فقط تست 10.1.5 را اجرا می‌کرد | توسعه Job با ابزارهای Pin‌شده و بررسی حضور ماژول‌های تست | بخش ۴ |

### تفسیر «Userinfo رد شود»
URIهای Backup (قالب 10.1.5) ذاتاً `user:password` دارند. پیاده‌سازی: Userinfo **مبهم** رد می‌شود (بدون `:`، چند `:` یا `@`، Encoding ناقص/حروف کوچک، کاراکتر غیرمجاز، خالی)، ولی Credential استاندارد پذیرفته می‌شود. اگر مقصود شما رد هر Userinfo بود، باید Credential از مسیر دیگری (نه URI) به `mongosh`/`mongodump` برسد؛ این تغییر طراحی جداگانه است.

## ۳. نتایج تست‌های منفی
- URI: 20 Host مخرب/مبهم (دلخواه، Port دیگر، Host اضافه/کم/تکراری، حروف بزرگ، IPv4/IPv6 غیرمجاز، Encoding در Host…)، RS اشتباه، 15 Userinfo مبهم، 19 الگوی Query (تکراری، ناشناخته، `tls`، `directConnection`، `authMechanism`…)، Scheme/مسیر/Fragment/کاراکتر (Unicode، نقل‌قول، Backslash، `@@`) رد می‌شوند. مقصد Production در Broker Staging و برعکس (Host و RS هر دو) رد می‌شود. در تست‌های End-to-End پس از هر رد، لاگ Docker بدون تغییر است (Docker اصلاً فراخوانی نشد) و متن درخواست (URI، Host، Password) در پاسخ تکرار نمی‌شود.
- DoS: Header ناقص، Header قطره‌چکانی، stdin ناقص، stdin قطره‌چکانی، Header/stdin بزرگ، قطع اتصال وسط درخواست، ۴ اتصال کند هم‌زمان + پنجمی رد می‌شود، Client که نمی‌خواند (Docker با خروجی ۳۲ MiB متوقف می‌شود)، و پس از Timeoutها درخواست معتبر بعدی موفق است. همه Brokerهای تست با کد 0 خارج می‌شوند و Docker فراخوانی نشد. هر تست روی Event (EOF/خروج فرایند) منتظر می‌ماند؛ Sleep تصادفی ندارد. سه اجرای پیاپی: 10/10 سبز.

## ۴. CI
Job `backup-local` (که `image` به آن `needs` دارد): نصب `rclone` 1.68.2 با SHA-256 پین‌شده، `gnupg`/`shellcheck`/`unzip` از Ubuntu، اجرای `test-backup-mongo.sh` و `run-tests.sh`، و بررسی اینکه ماژول‌های `test_broker_uri`، `test_broker_dos`، `test_broker`، `test_retention`، `test_restore`، `test_static` واقعاً در لاگ اجرا شده‌اند. شکست هر تست = شکست Job = عدم انتشار Image. نتیجه اجرای واقعی Actions در بخش ۶ ثبت می‌شود.

## ۵. بازبینی تکمیلی (فقط آنچه با تست اثبات شده)
| مورد | وضعیت |
|---|---|
| Argv دقیق/بدون Injection (Allowlist برابری کامل، بدون Shell) | VERIFIED (Synthetic، 18+ دستور مخرب) |
| `SO_PEERCRED` و Peer اشتباه | VERIFIED (Synthetic؛ در Unit واقعی NOT VERIFIED) |
| بدون Fallback به Docker مستقیم در حالت Broker | VERIFIED |
| Container از Unit ریشه‌ای، نه Client | VERIFIED (تست Container دیگر) |
| خروجی `inspect` به Client نمی‌رسد | VERIFIED |
| Environment Docker ثابت و بدون مقدار Client | VERIFIED با Docker ساختگی (CLI واقعی: NOT VERIFIED) |
| Docker Socket از مسیر ثابت | فقط تنظیم Environment اثبات شد؛ اتصال واقعی NOT VERIFIED |
| سازگاری Unit (`MaxConnections=4`، `MemoryMax`، `TasksMax`، Timeoutها) | تست ایستا؛ رفتار واقعی systemd NOT VERIFIED |

## ۶. محدودیت‌های باقی‌مانده و تصمیم نهایی
- **NOT VERIFIED (نیازمند Docker/systemd واقعی):** Docker CLI واقعی، Socket Activation و اجرای `Accept=yes`، `SystemCallFilter`/`MemoryDenyWriteExecute`/`PrivateDevices` با Python و Docker واقعی، `LoadCredential`، رفتار واقعی `MaxConnections` (رد اتصال پنجم)، `mongosh`/`mongodump` واقعی با URIهای تولیدشده، برابری مقدار `MONGO_HOSTS` در `backup-<env>.env` و `BROKER_MONGO_HOSTS` در Unit (اپراتور باید یکسان نصب کند؛ کد نمی‌تواند تطبیق را از بیرون ببیند).
- مهاجمی که کاربر Backup را کنترل دارد هنوز می‌تواند ۴ اسلات را تا ۳۰ ثانیه اشغال کند (DoS محدودشده، نه حذف‌شده)؛ Socket فقط برای همین کاربر باز است.
- stderr دستور Docker به Client برمی‌گردد (برای Client که خودش Credential را فرستاده است)؛ نشتی جدید نیست ولی محتوا اثبات‌شده تهی از Secret نیست.
- هنوز Fuzz مستقل و بازبینی خارجی انجام نشده است.
- **تصمیم:** Broker **برای نصب روی VPS آماده نیست**. این فاز فقط ریسک‌های A/B/C را در Repository بست. پیش‌نیاز نصب: تست در محیط ایزوله با Docker و systemd واقعی، Fuzz، بازبینی مستقل نهایی، و تأیید جداگانه مالک.

## ۷. شواهد Gate و اجرای واقعی GitHub Actions (ثبت‌شده پس از Push)
- Commit: `542420a` روی `docker-migration` (storefront)؛ `main` دست‌نخورده؛ ایمیل Commit `persboy.dev@gmail.com`.
- Gateهای محلی: Lint PASS؛ Typecheck PASS؛ Vitest 1167 پاس/3 Skip (Skip‌های قبلی پروژه)؛ Build با Environment ساختگی CI روی Node 24.24.0 PASS؛ Secret Scan تمیز؛ `test-backup-mongo.sh` 39 گروه PASS؛ تست‌های جدید 125 تست PASS (۱۳ تست URI، ۱۰ تست Slow Client، ۱۶ تست Broker قبلی/به‌روز، بقیه 10.2) با ۱ Skip؛ ۱۰.۱.۵ Core با `git diff 351d657` بدون تغییر.
- **Skip:** `test_static.StaticTests.test_08_old_script_unchanged_by_this_work` — در اجرای محلی روی کپی بدون `.git` Skip می‌شود (علت: Commit پایه `351d657` در کپی نیست). همان بررسی دستی در Checkout واقعی PASS شد؛ در CI با `fetch-depth: 0` اجرا می‌شود.
- **GitHub Actions، Run `50441513891`:** همه Jobها `success`: quality، backup-local، integration، edge، mongo-compose، image. Job `backup-local` (4m34s) Stepهای «نصب ابزار با rclone پین‌شده با SHA-256»، «تست 10.1.5» و «تست‌های backupctl/Broker (URI و Slow Client)» همگی success. Step آخر در Workflow شکست را اجباری می‌کند اگر `Ran N tests` یا هر یک از ماژول‌های `test_broker_uri`، `test_broker_dos`، `test_broker`، `test_retention`، `test_restore`، `test_static` در خروجی نباشند؛ پس success آن یعنی این ماژول‌ها واقعاً اجرا شده‌اند.
- محدودیت شواهد: متن خام لاگ Job از Sandbox قابل دانلود نبود (Host ذخیره لاگ بسته است)؛ شواهد از API نتیجه Step‌ها و از خود بررسی اجباری Workflow است، نه خواندن شمارنده در لاگ.
- Job `image` (Trivy، Smoke، Push) هم success شد چون به `backup-local` وابسته است.

## ۸. تصمیم نهایی
Broker **برای نصب روی VPS آماده نیست.** هیچ Unit/Broker نصب، فعال یا Restart نشد؛ هیچ Backup/Upload/Restore/Retention واقعی اجرا نشد؛ هیچ Credential چاپ یا ذخیره نشد.
