# خطة الموسم: نظام مجموعات دوري المواجهات من يناير 2027

المرجع: `docs/project-context.md`. قرارات المالك (2026-12-26). تحل محل `top16-twelve-plan.md`.

## القاعدة
- المجموعات 1 إلى 16 بـ12 لاعبًا، وكأس من 32 (أول اثنين من كل مجموعة) كل شهر.
- القرعة من يناير (يناير يُرتَّب بسجل ديسمبر): أقل أيام غياب، ثم الأكثر توقعات، ثم الأكثر إصابات دقيقة، ثم الأكثر نتائج صحيحة؛ لمن توقّع 5 أيام على الأقل.
- المجموعات 17 فما بعدها: أول اثنين يأخذان مقعدًا في 1 إلى 16 للشهر التالي بشرط 8 لاعبين و7 جولات.
- الجديد يدخل المجموعة الأخيرة حتى 12، ثم تُفتح مجموعة.
- الغياب من يناير في كل المجموعات: الجولة 1 هبوط فوري؛ بعدها إنذار ثم هبوط. البديل من المجموعات التالية، وآخر مجموعة يبقى غائبها.
- الاحتياط ليناير 2027 وحده. بديل الغائب يُرتَّب بسجل الشهر السابق.

## لم يُنفَّذ
- لا شيء من هذه المرحلة: التقارير نُفّذت في tg09c، ووسام مجموعات النخبة (1–16) في tg09d، و«بطل الشهر» باقٍ لكل المجموعات.

## التقسيم (d11)
- tg09a: الخطة كاملة، وقرعة يناير بها. (هذا السكربت)
- tg09b: بانتظار قرار المالك: إسكان الجديد عند التسجيل أم عند أول توقع، ومن توقّع أقل من 5 أيام.
- tg09c: التقارير وأبطال الشهر، وعنوان «مجموعات النخبة 1 إلى 9» في الإدارة.

## قرارات المالك بعد tg09a
- اللاعب الجديد يدخل بعد أول توقع له (كما هو، لا إسكان عند التسجيل).
- البديل والاحتياط: من توقّع في آخر يوم لُعب قبل التبديل (tg09b).

## حالة قرعة يناير 2027 (2026-12-27) <!-- NKh2h01 -->

### ما وُجد
- سطر يناير مسحوب مسبقًا (`drawn_at` 2026-12-22 22:13 UTC): 16 مجموعة × 12 = 192 مقعدًا، بلا مجموعات 17+. ليس من القرعة الآلية، وما دام موجودًا لن تجري.

### ما تأكّد على القاعدة الحيّة
- تجربة الحذف نجحت (`TRIAL OK`): لا قيد يمنعه، والأعداد 16 صف أدوار و192 مقعدًا و16 مجموعة وسطر الشهر.
- استعلام ترتيب القرعة يعمل: 279 مؤهّلًا. الاحتياط 3. الهجرات 0249–0254 مطبّقة. `server-release` فيه `h2h_season_plan.dart`.
- **الحذف الفعلي: تم** (أكّده المالك 2026-12-28؛ نسخة يناير فارغة).

### الاستئناف
1. شغّل استعلام الفحص (قراءة فقط).
2. إن كان `jan_row` يساوي 1: خذ النسخة، ثم شغّل مقطع الحذف بعد تغيير `true` إلى `false`، قبل الجمعة 1 يناير 00:00 بالرياض. إن كان 0: لا يلزم شيء.
3. الجمعة 1 يناير نحو 03:00 بالرياض يُغلق ديسمبر ثم تجري القرعة آليًا (تتأخر 3 أيام على الأكثر إن تأخرت نتيجة).
4. جولات يناير لا تُعتمد آليًا قبل تتويج بطل كأس ديسمبر (4 أيام بـ6 مباريات فأكثر)؛ اعتماد المشرف اليدوي لا ينتظر الكأس.

استعلام الفحص:

```sql
select
 (select count(*) from gamification.h2h_months
   where month_start = date '2027-01-01') as jan_row,
 (select max(day) from gamification.h2h_rounds
   where month_start = date '2026-12-01') as dec_last_round,
 (select string_agg(stage || ' ' || to_char(day, 'MM-DD'), ', ' order by day)
    from gamification.h2h_cup_stages
   where month_start = date '2026-12-01') as dec_cup,
 (select count(*) from gamification.h2h_cup_titles
   where month_start = date '2026-12-01') as dec_champion,
 (select string_agg(to_char(d, 'MM-DD') || '=' || n, ', ' order by d)
    from (select (fs.kickoff_at at time zone 'Asia/Riyadh')::date as d,
                 count(*) as n
            from competition.fixture_schedules fs
           where fs.hidden_at is null and not fs.is_test
             and exists (select 1 from competition.season_fixtures sf
                          where sf.fixture_id = fs.fixture_id)
             and (fs.kickoff_at at time zone 'Asia/Riyadh')::date
                 between date '2026-12-27' and date '2027-01-12'
           group by 1) x
   where n >= 6) as days_6plus;
```

النسخة قبل الحذف (قراءة فقط):

```sql
select json_build_object(
  'month', (select row_to_json(m) from gamification.h2h_months m
            where m.month_start = date '2027-01-01'),
  'groups', (select json_agg(l) from gamification.h2h_leagues l
             where l.month_start = date '2027-01-01'),
  'members', (select json_agg(x) from gamification.h2h_league_members x
              where x.month_start = date '2027-01-01'),
  'turns', (select json_agg(t) from gamification.h2h_league_turns t
            join gamification.h2h_leagues l on l.id = t.league_id
            where l.month_start = date '2027-01-01')
) as jan_backup;
```

مقطع الحذف (`trial = true` تجربة لا تغيّر شيئًا):

```sql
do $$
declare
  trial boolean := true;  -- true = no change, false = apply
  jan date := '2027-01-01';
  t int; m int; l int; h int;
begin
  alter table gamification.h2h_league_turns disable trigger h2h_league_turns_reject_mutation;
  alter table gamification.h2h_league_members disable trigger h2h_league_members_reject_mutation;
  alter table gamification.h2h_leagues disable trigger h2h_leagues_reject_mutation;
  alter table gamification.h2h_months disable trigger h2h_months_reject_mutation;

  delete from gamification.h2h_league_turns where league_id in
    (select id from gamification.h2h_leagues where month_start = jan);
  get diagnostics t = row_count;
  delete from gamification.h2h_league_members where month_start = jan;
  get diagnostics m = row_count;
  delete from gamification.h2h_leagues where month_start = jan;
  get diagnostics l = row_count;
  delete from gamification.h2h_months where month_start = jan;
  get diagnostics h = row_count;

  alter table gamification.h2h_league_turns enable trigger h2h_league_turns_reject_mutation;
  alter table gamification.h2h_league_members enable trigger h2h_league_members_reject_mutation;
  alter table gamification.h2h_leagues enable trigger h2h_leagues_reject_mutation;
  alter table gamification.h2h_months enable trigger h2h_months_reject_mutation;

  if (t, m, l, h) is distinct from (16, 192, 16, 1) then
    raise exception 'unexpected counts: % % % %', t, m, l, h;
  end if;
  if trial then
    raise exception 'TRIAL OK, nothing changed';
  end if;
end $$;

select count(*) as jan_left from gamification.h2h_months
where month_start = date '2027-01-01';
```

## جاهزية يناير (2026-12-27) <!-- NKh2h02 -->

### لماذا ظهر `days_6plus = null`
- الخادم يستورد المباريات لليوم ويومين بعده فقط (`provider_sync_scheduler.dart`)، فالاستعلام لم يرَ ما بعد 29 ديسمبر. ليس خللًا.

### المنتظر آليًا (توقيت الرياض وعدن)
- حتى الثلاثاء 29 ديسمبر 22:30: يُحدَّد نهائي كأس ديسمبر يوم الأربعاء 30 (7 مباريات في جدول الدوري الإنجليزي).
- الخميس 31 فجرًا: يُتوَّج البطل.
- الجمعة 1 يناير نحو 03:00: إغلاق ديسمبر ثم قرعة يناير.
- السبت 2 يناير: أول جولة في يناير.

### تجربة على Postgres محلي بكل الهجرات
- مع سطر 22 ديسمبر لا تكتب القرعة شيئًا. بعد الحذف نجح إغلاق ديسمبر ثم قرعة يناير.
- بعدد 279: 23 مجموعة من 12 ومجموعة أخيرة من 3 يملؤها الجدد، ولكلٍّ ترتيب أدوار، ولا احتياطي.
- لم يُشغَّل كود Dart: جمل SQL مأخوذة من المخازن، وتوزيع المجموعات منسوخ من `H2hSeasonPlan.draw`.

### تم الحذف (لا تُعِد تشغيله)
خذ النسخة (الاستعلام أعلاه)، ثم شغّل المقطع التالي كما هو. المنتظر `jan_left = 0` و`semi_results = 2`.

```sql
do $$
declare
  jan date := '2027-01-01';
  t int; m int; l int; h int;
begin
  alter table gamification.h2h_league_turns disable trigger h2h_league_turns_reject_mutation;
  alter table gamification.h2h_league_members disable trigger h2h_league_members_reject_mutation;
  alter table gamification.h2h_leagues disable trigger h2h_leagues_reject_mutation;
  alter table gamification.h2h_months disable trigger h2h_months_reject_mutation;

  delete from gamification.h2h_league_turns where league_id in
    (select id from gamification.h2h_leagues where month_start = jan);
  get diagnostics t = row_count;
  delete from gamification.h2h_league_members where month_start = jan;
  get diagnostics m = row_count;
  delete from gamification.h2h_leagues where month_start = jan;
  get diagnostics l = row_count;
  delete from gamification.h2h_months where month_start = jan;
  get diagnostics h = row_count;

  alter table gamification.h2h_league_turns enable trigger h2h_league_turns_reject_mutation;
  alter table gamification.h2h_league_members enable trigger h2h_league_members_reject_mutation;
  alter table gamification.h2h_leagues enable trigger h2h_leagues_reject_mutation;
  alter table gamification.h2h_months enable trigger h2h_months_reject_mutation;

  if (t, m, l, h) is distinct from (16, 192, 16, 1) then
    raise exception 'unexpected counts: % % % %', t, m, l, h;
  end if;
end $$;

select
 (select count(*) from gamification.h2h_months
   where month_start = date '2027-01-01') as jan_left,
 (select count(*) from gamification.h2h_cup_results r
    join gamification.h2h_cup_stages s on s.id = r.stage_id
   where s.month_start = date '2026-12-01' and s.stage = 'semi') as semi_results;
```

## فحص ليلة القرعة: الجمعة 1 يناير 00:15 بالرياض (قراءة فقط) <!-- NKh2h03 -->

بعد `h2h0030` يُغلق ديسمبر وتجري القرعة من 00:00 لا نحو 03:00 (يحل هذا محل الموعد المذكور أعلاه).

```sql
select
 (select to_char(drawn_at at time zone 'Asia/Riyadh', 'MM-DD HH24:MI')
    from gamification.h2h_months
   where month_start = date '2027-01-01') as jan_drawn,
 (select count(*) from gamification.h2h_league_members
   where month_start = date '2027-01-01') as jan_seats,
 (select count(*) from gamification.h2h_month_closures
   where month_start = date '2026-12-01') as dec_closed,
 (select count(*) from gamification.h2h_rounds
   where month_start = date '2026-12-01') as dec_rounds;
```

- النجاح: `jan_drawn` غير فارغ، و`jan_seats` أكبر من صفر، و`dec_closed` = 1.
- `dec_rounds` أقل من 19: ديسمبر لا يُغلق ولا تجري القرعة حتى تكتمل الجولة 19.
- `dec_rounds` = 19 و`dec_closed` = 0: جولة مقفلة لم تكتمل نتائجها (ينتظر 3 أيام على الأكثر)، أو مهمة `h2h-close` تفشل (سجل الأخطاء).
