# دليل: تنفيذ طلب حذف حساب وصل بالبريد (rdm09b، R10a2)

صفحة <https://nukhbaa.app/delete-account/> تعد من يطلب من بريده المسجّل بالحذف خلال **7 أيام** وبرد للتأكيد. هذه خطوات المالك اليدوية في Supabase: ‏SQL Editor ثم Storage.

**لم يُنفَّذ أي أمر هنا على أي قاعدة بعد.** أسماء الجداول والأعمدة قورنت بالهجرات قراءةً فقط.

## قبل أول طلب

`0256_week_pictures_erasure.sql` مطبَّقة على الإنتاج (2026-12-29)؛ بها تُمحى صور تتويج الأسبوع.

## قواعد لا تُكسر

- نفّذ فقط إن كان **عنوان المرسل** هو البريد المسجّل، لا بريداً مذكوراً في نص الرسالة.
- لا تستخدم «Delete user» في Authentication لحساب له ملف في المنصة: الحذف عندنا إخفاء هوية لا محو (`0178`)، والحذف من اللوحة إما ترفضه قيود السجل أو يمحو صف الحساب وما يتبعه.
- المستودع عام: لا تكتب فيه البريد ولا المعرّف.

## أين صور الدعم

في bucket خاص اسمه `support-images`:

| المسار | ما فيه |
|---|---|
| `p/<معرّف اللاعب>/` | ما رفعه اللاعب |
| `c/<معرّف المحادثة>/` | ما رد به المشرف |
| `legacy/<معرّف المحادثة>/` | صور قديمة نُقلت من قاعدة البيانات |

`delete_account` يمحو صفوف المحادثة لا الملفات. الحذف من داخل التطبيق يمحو الملفات بعده، أما SQL Editor فلا.

## الخطوات

### 1. حدّد الحساب

ضع البريد مكان `EMAIL`:

```sql
select a.id as user_id, (u.id is not null) as has_profile,
       u.role, u.display_name
  from auth.users a
  left join identity.users u on u.id = a.id
 where lower(a.email) = lower('EMAIL');
```

| النتيجة | العمل |
|---|---|
| لا صف | لا حساب بهذا البريد، أو حُذف من قبل. ردّ بذلك واطلب الإرسال من البريد المسجّل. |
| `has_profile = false` | سجّل ولم يدخل التطبيق: احذفه من Authentication ثم Users، وانتقل إلى الخطوة 6. |
| `role` ليس `user` | حساب مشرف: الدالة ترفضه. أزل صلاحيته أولاً. |
| `role = user` | تابع. |

### 2. احذف الحساب

**لا رجوع بعد هذه الخطوة.** ضع `user_id` مكان `USER_ID`:

```sql
select identity.delete_account('USER_ID'::uuid) as deleted;
```

المنتظر `true`. ثم انتظر دقيقتين حتى يقرأ الخادم التغيير، فلا يرفع الحساب صورة بعدها.

### 3. اعرض صور الدعم المتبقية

بلا أي معرّف، ويشمل بقايا أي حذف سابق:

```sql
select o.name
  from storage.objects o
 where o.bucket_id = 'support-images'
   and o.name not like '%/.emptyFolderPlaceholder'
   and (
     (split_part(o.name, '/', 1) = 'p'
      and not exists (
        select 1 from identity.users u
         where u.id::text = lower(split_part(o.name, '/', 2))
           and u.deleted_at is null))
     or
     (split_part(o.name, '/', 1) in ('c', 'legacy')
      and not exists (
        select 1 from support.conversations c
         where c.id::text = lower(split_part(o.name, '/', 2))))
   )
 order by o.name;
```

### 4. احذفها من Storage

من Storage ثم `support-images` احذف كل ملف ظهر. يجوز حذف مجلد اللاعب أو المحادثة كله، **لا** `p` أو `c` أو `legacy` نفسها. لا تحذف بـSQL: يبقى الملف في التخزين. أعد الخطوة 3: المنتظر **لا صفوف**.

### 5. تحقّق

```sql
with t as (select 'USER_ID'::uuid as id)
select
  (select count(*) from identity.users u, t
    where u.id = t.id and u.deleted_at is not null
      and u.email is null and u.display_name is null
      and u.avatar_bytes is null) as anonymised,
  (select count(*) from support.conversations c, t
    where c.player_id = t.id) as support_left,
  (select count(*) from chat.h2h_messages m, t
    where m.sender_id = t.id) as chat_left,
  (select count(*) from competition.week_champions w, t
    where w.user_id = t.id and w.photo_bytes is not null)
  + (select count(*) from competition.week_podium w, t
    where w.user_id = t.id and w.photo_bytes is not null)
    as week_photos_left;
```

المنتظر: `1, 0, 0, 0`. إن كانت `week_photos_left` أكبر من 0 فـ`0256` غير مطبّقة.

### 6. ردّ من nukhbaa.app@gmail.com

> حذفنا حسابك في نُخبة. محونا البيانات المبيّنة في صفحة حذف الحساب، وتبقى توقعاتك ونقاطك السابقة بلا اسم ولا بريد: https://nukhbaa.app/delete-account/

## فحص دوري (مع النسخة الاحتياطية الشهرية)

- شغّل استعلام الخطوة 3: الحذف من داخل التطبيق يحاول محو الصور مرة واحدة ولا يسجّل فشله.
- مرة واحدة: تأكد أن bucket `avatars` القديم (من `0032`، وهو **عام**) فارغ. المنتظر `0`:

```sql
select count(*) from storage.objects
 where bucket_id = 'avatars'
   and name not like '%.emptyFolderPlaceholder';
```

## النسخ الاحتياطية

`db-backup` يحتفظ بالنسخة 90 يوماً، وفيها بيانات الحساب قبل حذفه. قبل استرجاع نسخة على القاعدة الحية خذ معرّفات المحذوفين بعد تاريخها، ثم أعد `delete_account` عليها بعد الاسترجاع. ضع تاريخ النسخة (مثل `2027-01-01`) مكان `BACKUP_DATE`:

```sql
select id from identity.users where deleted_at >= 'BACKUP_DATE';
```
