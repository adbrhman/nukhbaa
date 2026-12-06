# دليل: تجربة استرجاع قاعدة البيانات من النسخة الاحتياطية (hard02، بند L-61)

أُنشئ في 2026-12-06. النسخ قائم (`.github/workflows/db-backup.yml`: كل ثلاثاء 01:30 UTC، مشفّر AES-256، يبقى 90 يوماً)، **ولم تُجرَّب نسخة قط**. نسخة لم تُجرَّب لا يُعرف أنها تنفع. هذا الدليل خطوات المالك اليدوية (لا سكربت ينفّذها)، ونتيجة كل تجربة تُسجَّل في الجدول الأخير.

## قواعد لا تُكسر

- الاسترجاع إلى **مشروع Supabase تجريبي جديد فارغ**، ولا يُستعمل رابط المشروع الحيّ في أي أمر هنا.
- المستودع عام: لا تُضع فيه النسخة ولا العبارة السرية ولا أي رابط اتصال.
- الصق الأوامر ولا تكتبها: لوحة المفاتيح العربية تفسد الأوامر الإنجليزية.

## الخطوات

**0. العبارة السرية.** `BACKUP_PASSPHRASE` يجب أن تكون عندك في مكان خارج GitHub. إن لم تجدها فالنسخ كلها بلا قيمة: سجّل ذلك في الجدول وأنشئ عبارة جديدة (سر جديد في إعدادات المستودع) قبل أي شيء آخر.

**1. مشروع تجريبي.** أنشئ مشروعاً جديداً في Supabase باسم يدل على أنه تجريبي. من Connect انسخ رابط **Session pooler** (IPv4، المنفذ 5432) وخزّنه في المتغير (الصقه بين علامتي اقتباس مفردتين):

```bash
export TEST_DB_URL='postgresql://postgres.<ref>:<password>@<host>:5432/postgres'
```

**2. أحدث نسخة.** GitHub > Actions > db-backup > أحدث تشغيل ناجح > Artifacts: `nukhbaa-db-<STAMP>`. نزّله وسجّل الـSTAMP. (أدوات Termux المحتملة: `pkg install gnupg postgresql unzip`؛ لم يُتحقَّق من أسماء الحزم.)

**3. فك التشفير** (يطلب العبارة السرية):

```bash
mkdir -p ~/restore-test && cd ~/restore-test
unzip nukhbaa-db-*.zip
gpg --decrypt nukhbaa-db-*.tar.gz.gpg > backup.tar.gz
tar -xzf backup.tar.gz
ls -la backup
```

يجب أن ترى `roles.sql` و`schema.sql` و`data.sql` و`auth_data.sql` وكلها غير فارغة. إن لم يُفك التشفير فهذا نتيجة التجربة: سجّلها.

**4. الاسترجاع** بصيغة وثائق Supabase «Backup and Restore using the CLI» (قُرئت في 2026-12-06). ضمّ `auth_data.sql` بعد `data.sql` إضافة من هذا الدليل لا من الوثائق، لأن `db-backup.yml` يفرغ حسابات Auth في ملف منفصل:

```bash
cd ~/restore-test/backup
psql \
  --single-transaction \
  --variable ON_ERROR_STOP=1 \
  --file roles.sql \
  --file schema.sql \
  --command 'SET session_replication_role = replica' \
  --file data.sql \
  --file auth_data.sql \
  --dbname "$TEST_DB_URL"
```

إن ظهر خطأ صلاحيات يخص `supabase_admin`، فالوثائق تقول: افتح `schema.sql` وعلّق الأسطر التي فيها `ALTER ... OWNER TO "supabase_admin"` ثم أعد الأمر. سجّل أول خطأ بنصه. الفشل نتيجة صالحة للتجربة، فلا تُكرر المحاولة بلا نهاية.

**5. الفحص بعد الاسترجاع** (قراءة فقط). شغّل في SQL Editor للمشروع التجريبي ثم للحيّ وقارن:

```sql
select count(*) from auth.users;
select count(*) from identity.users;
select count(*) from prediction.predictions;
select count(*) from prediction.fixture_predictions;
select count(*) from competition.fixture_schedules;
select max(version) from ops.applied_migrations;
```

المتوقع: أعداد قريبة من الحيّ وليست مطابقة (النسخة عمرها حتى 7 أيام)، وآخر إصدار هجرة يساوي آخر ما كان مطبّقاً وقت النسخة.

**6. ما قد لا تغطيه الملفات الأربعة** (لم يُتحقَّق منه، فيُسجَّل في التجربة): ملفات Storage (هجرات 0026 و0196 و0210 تنشئ حاويات، و`db-backup.yml` يفرغ قاعدة البيانات وحدها)، وإعدادات المشروع نفسه (مزوّدو الدخول مثل Google، وSMTP). سجّل لكل منها أين نسخته الأخرى إن وُجدت.

**7. التنظيف.** احذف `~/restore-test` من الجهاز، واحذف المشروع التجريبي أو أوقفه.

## سجل التجارب

يُغلق بند L-61 في `docs/remediation-plan.md` بعد أول سطر **نجاح** هنا. لا تُكتب في الجدول روابط ولا كلمات سر.

| التاريخ | STAMP | المدة | النتيجة | ملاحظات (أول خطأ، وما أُصلح، وما لم تغطه النسخة) |
|---|---|---|---|---|
| لم تُجرَ تجربة بعد | | | | |

<!-- NK_HARD_02 -->
