# دليل: مفاتيح التوقيع والنشر (rdm10a، R10b)

المستودع عام: هنا أسماء المفاتيح فقط، لا قيمها. GitHub لا يعرض قيمة secret بعد حفظها، فما لا نسخة له خارجه لا يُقرأ منه.

## 1. ما لا يُستعاد إن ضاع

| المفتاح (GitHub Secrets) | إن ضاع |
|---|---|
| `ANDROID_KEYSTORE_BASE64` و`ANDROID_KEYSTORE_PASSWORD` و`ANDROID_KEY_ALIAS` و`ANDROID_KEY_PASSWORD` (وبصمتها `ANDROID_CERT_SHA256`) | لا يثبَّت تحديث فوق النسخ المثبَّتة من خارج المتجر |
| `BACKUP_PASSPHRASE` | لا تُفتح نسخ القاعدة السابقة |
| `SIGNING_BACKUP_PASSPHRASE` | لا تُفتح نسخة المفتاح السابقة؛ صدّر نسخة جديدة بعبارة جديدة |

## 2. ما يُعاد إصداره

| المفتاح | أين يُستعمل | مصدره |
|---|---|---|
| `SUPABASE_DB_URL` و`NUKHBA_PG_PASSWORD` | GitHub وبيئة الخادم | كلمة مرور القاعدة في Supabase؛ حدّث الموضعين معاً |
| `NUKHBA_SUPABASE_SERVICE_KEY` و`NUKHBA_SUPABASE_JWT_SECRET` | بيئة الخادم | Supabase. تدوير `JWT_SECRET` قد يُنهي الجلسات ويغيّر مفاتيح API: لا تدوّره دون خطة |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | بيئة الخادم | Firebase: أنشئ مفتاحاً جديداً ثم احذف القديم |
| `GOOGLE_SERVICES_JSON_BASE64` | GitHub | ملف `google-services.json` من Firebase |
| `NUKHBA_FOOTBALL_DATA_API_KEY` و`NUKHBA_HIGHLIGHTLY_API_KEY` | بيئة الخادم | مزوّدا النتائج |
| `NUKHBA_GITHUB_TOKEN` | بيئة الخادم | GitHub |

## 3. النسخة الاحتياطية لمفتاح التوقيع

مرة واحدة، ثم عند تغيّر المفتاح:

1. أضف secret باسم `SIGNING_BACKUP_PASSPHRASE` (20 حرفاً أو أكثر، غير كلمة مرور المفتاح)، واحفظها خارج GitHub.
2. من Actions ثم Signing key export ثم Run workflow، اختر `backup`.
3. نزّل الملف خلال يوم، وفكّ الضغط، وطابِق `sha256sum` لملف `.7z` مع ملخص التشغيل.
4. افتحه مرة (ZArchiver أو `7z x`) وتأكد أن `KEY-INFO.txt` موجود.
5. احفظ نسختين خارج GitHub، ثم احذف الـ artifact من صفحة التشغيل.

واحفظ `BACKUP_PASSPHRASE` خارج GitHub أيضاً.

## 4. إن تسرّب مفتاح

- حذفه من git لا يكفي: السجل العام يحتفظ به. أصدر مفتاحاً جديداً وألغِ القديم.
- مفتاح توقيع التطبيق لا يُستبدل ببساطة: مفتاح مختلف يعني تعذّر التحديث فوق المثبَّت.

## 5. فحص المستودع

    bash tooling/ci/check_no_secrets.sh

يعمل في Build Verification عند كل push، أي بعد النشر: شغّله قبل الـ push. يفحص الملفات المتتبَّعة فقط؛ **لا يفحص** تاريخ git، ولا كلمات المرور، ولا مفاتيح مزوّدي النتائج.
