# خطة: إضافة «الأسبوع» (ترتيب الأسبوع وتتويج بطل الأسبوع) (413 إلى 422)

> **هذا الملف يحلّ محل خطة المسابقات الخمس (402 إلى 410)** التي أنهاها المالك في حساب آخر. بقي الاسم `ten-groups-elite-cup-plan.md` كما هو ليعمل أمر النسخ `cp docs/handoff/ten-groups-elite-cup-plan.md /sdcard/Download/` دون تغيير. المرجع الحالي لهذا الإصلاح هو هذا الملف.

ملحق القسم 13 من `docs/handoff/owner-audit-plan.md`. البروتوكول: `docs/agent-script-protocol.md`. القالب: `docs/handoff/fix-section-template.md`.

> **آخر تحديث لهذا الملف: 2026-12-04.** الترقيم **مؤكد** من مستودع المالك: آخر سكربت في session-log هو `412_docs_push_state`، وآخر هجرة `0230_team_crest_links.sql`، فالخطة تبدأ من **413** والهجرة **`0231`**. المسودة قُرئت من الـzip الذي ينتهي عند 401e، ولا `.git` فيه ولا Dart ولا Flutter في بيئة الإعداد.

## طريقة العمل
كما في الخطة السابقة وفي `docs/agent-script-protocol.md`: سكربت واحد لكل تغيير وسكربت واحد في كل رد، الحقائق من الشجرة لا من الذاكرة، البيانات قبل الخادم والخادم قبل التطبيق والتوثيق آخراً، الاختبارات عبر نقاط الدخول الحقيقية ويُشغَّل معها `test/audit/`، ولا دفع إلا بإذن المالك.

### الإصلاحات المسجّلة
- **القسم 13:** «الأسبوع»: ترتيب أسبوعي مشتق من نقاط الشهر، وتتويج بطل الأسبوع تلقائياً وبتدخل المالك. السكربتات 413 إلى 422. الحالة: لم يبدأ.

## تحديث الخطة تلقائياً مع كل سكربت
كل سكربت من 413 إلى 422 يعدّل **هذا الملف** (`docs/handoff/ten-groups-elite-cup-plan.md`) في رقعته نفسها، فيدخل التعديل في الـzip الذي يبنيه `handoff.sh` دون أي سكربت إضافي. التعديل شيئان:
1. **صفّه في «جدول المتابعة»:** الحالة «نُفّذ (NK4xx)» مع ما تحقق وما لم يتحقق (اختبار لم يُشغَّل، تحقق مؤجل، قرار معلّق).
2. **سطر «الحالة الحالية» في آخر الملف:** الخطوة التالية الدقيقة بعد السكربت.

شرطان: الملف **مُتتبَّع** في git (غير المتتبَّع لا يدخل الـzip)، ولا يُلمس غير صف السكربت وسطر الحالة إلا بإذن المالك. الجلسة الجديدة في أي حساب تقرأ هذا الملف وحده، وأول صف غير منتهٍ فيه هو السكربت التالي، ويقرأ `handoff-prompt.txt` آخر سكربت من session-log كالمعتاد. السكربت 422 يختم الملف.

## 13. إصلاح لاحق: «الأسبوع» (413 إلى 422)

طلب المالك 2026-12-04: خطة إصلاح جديدة بنفس نظام الخطة السابقة، موضوعها تبويب «الأسبوع» وبطل الأسبوع كما في المسودة المرفقة (كتبها مساعد آخر دون تعديل أي ملف).

### تصميم المسودة (قرارات يغيّرها المالك بكلمة قبل سكربتها)
1. **الأسبوع ليس موسماً ثانياً:** ترتيب مشتق من نقاط الشهر نفسها، محدد بوقت ركلة البداية بتوقيت الرياض، وقد يعبر حدود شهرين.
2. **حدود الأسبوع:** من الاثنين 00:00 إلى الاثنين التالي بتوقيت الرياض.
3. **الأسماء:** `week_contest` في الكود و«الأسبوع» في الواجهة، ولا يُلمس «الدوري الأسبوعي» القديم (0061).
4. **النقاط والتعادل (عدّله المالك 2026-12-04):** التتويج كما في الشهر تماماً، بلا مكافأة تتابع. وكاسر التعادل على الصدارة بهذا الترتيب: نقاط الأسبوع، ثم النتائج الصحيحة (الدقيقة ثم الاتجاه الصحيح)، ثم الأكثر نقاطاً بنقاط الشهر قبل بداية الأسبوع (التفصيل في «قرارات المالك 2026-12-04»)، ثم الحساب الأقدم، وإن تساويا يُبلَّغ المالك فيقرر.
5. **التتويج التلقائي:** بعد آخر مباراة في الأسبوع بخمس دقائق، بنفس شروط الشهر، بمفتاح مالك منفصل.
6. **تدخل المالك:** يختار أي لاعب شارك في الأسبوع ويكتب سبباً إلزامياً، ويستبدل تتويجاً تلقائياً؛ الصف القديم يبقى مؤرشفاً؛ كل خطوة في `owner_audit_log`. (عُدّل بقرار المالك 2026-12-05: كالشهر، فلا استبدال بعد التتويج، ويختار المالك بين المتعادلين على الصدارة وحدهم؛ والسبب باقٍ إلزامياً.)
7. **الاحتفال** 24 ساعة (الشهر 48)، بلا جائزة نقدية (قرار 2026-11-09). **لا تاج** بجانب الأسماء للأسبوعي، فيظهر في سجله وترتيبه فقط.
8. ترتيب التبويبات: الشهر، اليوم، الأسبوع، الموسم، أصدقائي.
9. **تبويب الإدارة (طلب المالك 2026-12-04):** «بطل الأسبوع» تبويب ثالث في «الترتيب والأبطال» بلوحة الإدارة بجانب «بطل الشهر» و«كأس النخبة» (`AdminTabbedSection` في `admin_shell.dart`)، بنفس واجهة بطل الشهر (`champion_admin_section.dart`): اختيار الأسبوع، الترتيب النهائي، الصورة، معاينة الاحتفال، ثم التتويج.

### حقائق مؤكدة من الشجرة
- الشهر: `competition.month_champions` (الهجرة `0077_month_champions.sql`، المفتاح الأساسي `(season_id, user_id)`)، و`competition.month_podium` (`0191_month_podium.sql`)، و`competition.month_crown_notices` (`0199_month_auto_crown.sql`، أنواعها `crowned` و`tie` و`changed` و`empty`).
- التتويج التلقائي: `AutoCrownMonths` في `packages/application/lib/src/leaderboard/auto_crown_months.dart`، ومجدوله `apps/server/lib/scheduler/month_crown_scheduler.dart` بفاصل `monthCrownTick` دقيقتان.
- الترتيب: `FixtureLeaderboard.rankTotals` تستعمله `month_final_board.dart` و`get_group_month_board.dart` و`get_live_standing.dart`.
- أسبوع الرياض من الاثنين إلى الأحد معرَّف فعلاً في `packages/application/lib/src/notification/send_prediction_reminders.dart` (`weeklyCap`، و`today.weekday - DateTime.monday`)؛ وقراءات المباريات بالتاريخ تستعمل `AT TIME ZONE 'Asia/Riyadh'`.
- «الدوري الأسبوعي» القديم: `gamification.weekly_leagues` و`weekly_league_members` و`weekly_league_closures` (`0061_weekly_leagues.sql`)، فلا تعارض مع `week_*`.
- سجل المالك: `admin.owner_audit_log` (`0219_owner_audit_log.sql`).
- مفاتيح المالك: `ops.owner_switches` (`0218_owner_switches.sql`)، ومفتاح التتويج الحالي اسمه **`crowning`** لا `month_crowning`.
- آخر هجرة في هذا الـzip `0230_team_crest_links.sql`.

### ما يخالف المسودة أو يزيدها (يُعالج في السكربتات)
- **الاستبدال المؤرشف جديد على النمط:** رأس `0077` يقول إن الصف لا يُحذف وإن البطل الخاطئ لا يُعدَّل، وإنما تُبدَّل الصورة فقط، وتحرس ذلك triggers. فاستبدال بطل الأسبوع ليس نسخاً لـ`month_champions`: يحتاج تصميماً صريحاً (عمود أو جدول أرشيف) وقواعد trigger خاصة، يُحسم في 413 قبل كتابة الهجرة، ويُقرأ معناه `changed` في `0199` ليُبنى عليه.
- **قيد المفاتيح:** جدول `ops.owner_switches` في `0218` يقيّد `switch_key` بـ`check (switch_key in ('crowning'))`. إضافة `week_crowning` تعني توسيع القيد (إضافي) على آخر شكل له في الشجرة الحالية، فيُقرأ ملف الهجرات الأحدث قبل 413.

### لم أتحقق منه (يُقرأ قبل السكربت المعني، ولا يُبنى عليه الآن)
- أن مسارات `/owner/*` تردّ 404 لغير المالك، وأن تبويبات «الإدارة العامة للمالك» تظهر للمالك فقط (قبل 417 و421).
- ترتيب تبويبات الصفحة الرئيسية وفهرس «أصدقائي» (3 إلى 4) وما يُكسر من اختبارات (قبل 419). الوحيد الذي وجدته `season_leaderboard_screen.dart` وفيه تبويبان فقط، وليس هو الصفحة المقصودة.
- أن اسم الموسم `MM/YYYY` وأن `scoring.fixture_scores` مربوطة بمشارك الموسم (قبل 414).
- مفتاح نشر الأسبوع وتوزيع المهام في `composition_root.dart` (قبل 416).

### ما ينتظر تأكيد المالك قبل 413
1. ~~آخر سكربت ورقم آخر هجرة~~ **تم 2026-12-04:** آخر سكربت 412 وآخر هجرة 0230، فالترقيم 413 إلى 422 والهجرة 0231.
2. قاعدة الالتزام: بروتوكول الشجرة (القسم 2) يجعل السكربت يلتزم محلياً، والمسودة تقول إن قاعدة المالك: staging فقط والـcommit والـpush يدوياً. المعتمد هنا قاعدة المالك كما ذُكرت في المسودة، ويصحّحها بكلمة إن لم تكن كذلك.

### قرارات المالك 2026-12-04 (بعد 413)
1. التتويج كالشهر تماماً: بند 5 من التصميم يبقى كما هو.
2. كاسر التعادل على الصدارة: نقاط الأسبوع، ثم النتائج الصحيحة، ثم نقاط الشهر قبل بداية الأسبوع، ثم الحساب الأقدم، ثم المالك. فتحل «نقاط الشهر» محل «الحساب الأقدم» كأول كاسر بعد النتائج، ويبقى الأقدم والمالك احتياطاً أخيراً.
3. «نقاط الشهر قبل الأسبوع»: الأسبوع الأول من الشهر يكسره الأكثر نقاطاً في الشهر السابق، والثاني الأكثر نقاطاً في الشهر الحالي خلال الأسبوع الأول، والثالث خلال الأول والثاني، وهكذا إلى الرابع.
4. تبويب «بطل الأسبوع» ثالث في «الترتيب والأبطال» (بند 9 من التصميم، وصف 421).

**افتراضات كتبتها لتفسير كلام المالك، وتُعدَّل بكلمة قبل 414:**
- يُنسب الأسبوع إلى شهر يوم أحده، فالأسبوع الذي يحوي أول الشهر هو أسبوعه الأول. مثال: من 30 نوفمبر إلى 6 ديسمبر هو الأسبوع الأول من ديسمبر، وكاسره نقاط نوفمبر.
- «نقاط الشهر قبل الأسبوع» = مجموع نقاط مباريات ذلك الشهر التي ركلتها قبل اثنين الأسبوع 00:00 بتوقيت الرياض، وللأسبوع الأول مجموع الشهر السابق كاملاً، وإن لم يوجد شهر سابق فالصفر للجميع.
- «النتائج الصحيحة» = الدقيقة ثم الاتجاه الصحيح كما في ترتيب الشهر، وعدد التوقعات (`decidedCount`) لا يكسر تعادل الأسبوع (الشهر يكسره).
- ترتيب لوحة الأسبوع يتبع قاعدة التتويج نفسها، كي لا يخالف صاحب المركز الأول فيها المتوَّج.

### جدول المتابعة
| # | السكربت | الملفات | الحالة |
|---|---|---|---|
| 413 | هجرة `0231` إضافية: `week_champions` (استبدال مؤرشف بلا حذف)، و`week_podium`، و`week_crown_notices`، ومفتاح المالك `week_crowning` (مع توسيع القيد)، واختبار SQL يشغَّل مرتين | `supabase/migrations/0231_*.sql`، `supabase/tests/`، session-log | نُفّذ (NK413): الهجرة والاختبار في سكربت واحد؛ لم يُشغَّل الاختبار بعد (يعمل في CI db-tests بعد الدفع) |
| 414 | domain و application: نافذة الأسبوع، ترتيب الأسبوع بـ`rankTotals`، حالات الاستخدام، وكاسر التعادل بنقاط الشهر قبل الأسبوع (ويُختبر أسبوع بين شهرين وأسبوع أول الشهر) | `packages/domain`، `packages/application` | نُفّذ (NK414): domain: `WeekWindow` و`WeekBoard`؛ application: منفذا القراءة `WeekFixtureReader` و`WeekTotalsReader` و`WeekFinalBoard` و`GetWeekBoard`؛ اختبارات جديدة في الحزمتين. لم يُنفَّذ: حالات استخدام المرشحين والتتويج والاستبدال (تنتظر مستودع التتويج في 415 والمجدول في 416 والمسارات في 417)؛ الكود والاختبارات لم تُترجَم ولم تُشغَّل إلا على الجهاز |
| 415 | infrastructure: قارئ ترتيب الأسبوع (يستثني المخفي والتجريبي)، ومستودع التتويج، وتخزين مؤقت | `packages/infrastructure` | نُفّذ (NK415a وNK415b وNK415c): قارئا الأسبوع `PostgresWeekFixtureReader` و`PostgresWeekTotalsReader` بـSQL في `packages/infrastructure/lib/src/leaderboard/postgres_week_readers.dart`؛ ونُفّذ 415b (منافذ التتويج في application: `WeekChampionRepository` و`WeekPodiumRepository` و`WeekCrownNoticeStore`، ومحوّلاتها على `week_champions` و`week_podium` و`week_crown_notices` في `packages/infrastructure/lib/src/leaderboard/`)؛ ونُفّذ 415c (`CachedWeekFixtureReader` و`CachedWeekTotalsReader` في `cached_leaderboard_readers.dart`: مدة 60 ثانية لمباريات المدى و30 ثانية للمجاميع، للعرض فقط)؛ الاستعلامات لم تُجرَّب على Postgres والاختبارات لم تُشغّل إلا على الجهاز |
| 416 | `AutoCrownWeeks` ومجدولها (على نمط `month_crown_scheduler.dart`) وربطها في composition root | `packages/application`، `packages/infrastructure`، `apps/server/lib/scheduler/`، `composition_root.dart` | نُفّذ (NK416): application: منفذ `WeekCrownStore` (حالة الأسبوع) و`AutoCrownWeeks` ومفتاح المالك `OwnerSwitch.weekCrowning`؛ infrastructure: `PostgresWeekCrownStore` باستعلامات بمعاملات مسمّاة على مدى الأسبوع (بلا هجرة جديدة)؛ server: `week_crown_scheduler.dart` (طور 10 ثوانٍ وفاصل دقيقتان) وحقل `autoCrownWeeks` وربطه في `composition_root.dart` وتشغيله في `main.dart`؛ ونص المفتاح في شاشة مفاتيح المالك؛ اختبارات جديدة في الحزم الثلاث. لم يُنفَّذ: الكود والاختبارات لم تُترجَم ولم تُشغّل إلا على الجهاز؛ الاستعلامات لم تُجرَّب على Postgres؛ استبدال المالك للبطل (417) |
| 417 | مسارات المالك `/owner/weeks/*`: قائمة، مرشحون، تتويج بسبب إلزامي (كالشهر: لا استبدال)، صورة | `apps/server`، contracts، `api_client` | جارٍ: 417a نُفّذ ثم صُحّح (NK417a2) بقرار المالك 2026-12-05 «كالشهر»: application: `OwnerWeeks` (قائمة آخر اثني عشر أسبوعاً بأبطالها ومنصاتها، وصفحة الأسبوع بحالته ولوحته وسجل تتويجاته، وتتويج المالك لأسبوع انتهى ولم يُتوَّج (`week.already_crowned` بعد ذلك: لا استبدال)، ولا يُتوَّج إلا لاعب متعادل مع الأول (`week.not_first`) بسبب إلزامي من 1 إلى 500 حرف لأن قيد قاعدة البيانات يطلبه، وصورة التتويج) وأصناف `OwnerWeekSummary` و`OwnerWeekDetail`؛ `crown` تردّ `OwnerWeekDetail` لا `OwnerWeekCrowned` (حُذف)؛ لا تقرأ المفتاح `week_crowning` لأن المالك يتوّج يدوياً والمفتاح مطفأ (كما `CrowningGuard` للشهر)؛ المنصة يثبّتها المجدول لا المالك؛ اختبار. 417b نُفّذ (NK417b): contracts: `owner_weeks_dto.dart` (`OwnerWeeksDto` و`OwnerWeekSummaryDto` و`OwnerWeekDetailDto` و`OwnerWeekChampionDto` و`OwnerWeekPodiumDto` و`OwnerWeekBoardLineDto` و`OwnerWeekStateDto` وجسم التتويج `OwnerWeekCrownDto`، بلا حقل `replaced`)؛ server: `owner_week_dto_mapper.dart` ورابط صورة التتويج `/weeks/{الأسبوع}/photos/{اللاعب}?v=` على صيغة الشهر (مساره يُبنى في 418)؛ اختباران. 417c نُفّذ (NK417c): server: المسارات الأربعة `GET /owner/weeks` و`GET /owner/weeks/{الأسبوع}` و`POST /owner/weeks/{الأسبوع}/crown` (الجسم `OwnerWeekCrownDto`) و`POST /owner/weeks/{الأسبوع}/photos/{اللاعب}` (بايتات الصورة ونوعها في `Content-Type` كمسار صورة الشهر، وحدّها 512 ك.ب)، خلف بوابة المالك، وتردّ `503 weeks.unavailable` حيث لا حالة استخدام؛ وحقل `ownerWeeks` في `composition_root.dart` (الباني `_` و`forTesting` والحقل والبناء من مستودعات Postgres)؛ واختبار المسارات `owner_weeks_routes_test.dart`. 417d نُفّذ (NK417d): api_client: في `AdminApi` أربع دوال لمسارات المالك: `ownerWeeks` (`GET /owner/weeks`) و`ownerWeek(week)` (`GET /owner/weeks/{الأسبوع}`) و`crownOwnerWeek` (`POST .../crown` بجسم `OwnerWeekCrownDto` والسبب مطلوب) و`setOwnerWeekPhoto` (`POST .../photos/{اللاعب}` بايتات الصورة ونوعها كصورة الشهر)، وكلها تردّ `OwnerWeeksDto` أو `OwnerWeekDetailDto`؛ اختبار `owner_weeks_api_test.dart` عبر `AdminApi` و`ApiTransport`. لم يُنفَّذ: الكود والاختبار لم تُترجَم ولم تُشغَّل إلا على الجهاز؛ بقي: 418 (مسارات اللاعب ومنها خدمة صورة التتويج) |
| 418 | مسارات اللاعب: ترتيب الأسبوع، أبطال الأسابيع، الصورة | `apps/server`، contracts، `api_client` | لم يبدأ |
| 419 | التطبيق: تبويب «الأسبوع» والتنقل بين الأسابيع وl10n عربي وإنجليزي، وتعديل فهرس «أصدقائي» وما يتأثر من اختبارات، واختبار 360px ونص ×2 | `apps/mobile`، ARB، الاختبارات | لم يبدأ |
| 420 | التطبيق: احتفال بطل الأسبوع (24 ساعة)، والمنصة، وسجل أبطال الأسابيع | `apps/mobile` | لم يبدأ |
| 421 | لوحة الإدارة: تبويب «بطل الأسبوع» ثالثاً في «الترتيب والأبطال» (`admin_shell.dart`، بنمط `champion_admin_section.dart`) | `apps/mobile/lib/features/admin` | لم يبدأ |
| 422 | التوثيق الختامي: project-context وsession-log وهذا الملف | docs | لم يبدأ |

الترتيب: الهجرة أولاً ثم الخادم ثم التطبيق ثم التوثيق. لا يُسلَّم 414 قبل أن يحسم المالك بنود التصميم أعلاه ويحسم بند «ما ينتظر تأكيد المالك».

### مخاطر مسجّلة
- التطبيقات القديمة لا تتأثر لأن كل المسارات جديدة.
- ترتيب النشر: تطبيق `0231` يدوياً من SQL Editor، ثم الدفع بإذن المالك، الخادم قبل التطبيق.
- خمسة تبويبات على 360px مع نص ×2 قد تفيض، فتُختبر.

### ملاحظات التسليم
- لا Dart ولا SQL ولا شبكة في بيئة الإعداد: التحليل والاختبارات تُشغَّل على جهاز المالك (`dart format` ثم `dart analyze --fatal-warnings` ثم الاختبارات المتأثرة).
- الاختبارات عبر الشاشة الحقيقية و`ProviderScope` override، وتكبير الشاشة قبل اختبار عنصر أسفل قائمة.
- أي تتويج يُنشأ خطأً لا يُحذف: يُستبدل بالمسار المؤرشف.
- الملف يُلتزم به في git (`docs/handoff/ten-groups-elite-cup-plan.md`) كي ينزل الزيب والملف المنفرد بنسخة واحدة.

---

### تحديث القسم 9 عند البدء (انسخ هذا السطر في «الحالة الحالية»)
- **إصلاح جديد (413 إلى 422)** قيد التخطيط بطلب المالك 2026-12-04: «الأسبوع» وبطل الأسبوع. الخطة السابقة (402 إلى 410) أنهاها المالك. الخطوة التالية الدقيقة: السكربت 413، بعد أن يحسم المالك بنود التصميم.

## قاعدة الانقطاع (بلوغ حدّ الحساب)
- كل ما في بيئة Claude يضيع عند بلوغ الحد: لا يُعدّ العمل منجزاً إلا بعد تسليم سكربته أو ملفه في الرد نفسه.
- يُسلَّم أول جزء مكتمل فوراً (413a الهجرة ثم 413b اختبارها)، ولا يُؤجَّل التسليم إلى ما بعد القراءة والتصميم والاختبار.
- قرار التصميم المحسوم يُسجَّل في «الحالة الحالية» بسكربت docs صغير قبل كتابة الهجرة.
- بعد كل سكربت يذكر سطر «الحالة الحالية» آخر سكربت منفَّذ والخطوة التالية الدقيقة.
- الحساب الجديد يقرأ هذا الملف ثم آخر سكربت في session-log، ويبدأ من أول صف «لم يبدأ» دون إعادة تصميم ما حُسم.
- لا يُنقل الـzip إلى حساب آخر قبل أن يطبع فحص التسليم OK.

## سجل التحقق

| السكربت | ما تحقق منه وكيف | ما لم يتحقق | علامة NK |
|---|---|---|---|
| 413 | قُرئت من الشجرة: 0077 و0191 و0199 (نمط الشهر) و0218 و0221 و0225 (آخر شكل لقيد المفاتيح، وفيه ستة مفاتيح) و0219 (سجل المالك) و`auto_crown_months.dart` (التتويج التلقائي يعمل بمعرّف المالك)؛ فُحص ASCII وتوازن `$$` و`$q$` وbegin/commit وتساوي عدد create trigger مع drop trigger؛ السكربت جُرِّب مرتين على نسخة git (الثانية لا تغيّر شيئاً) ومع إخفاق مفتعل (التراجع يُبقي الشجرة نظيفة) | الهجرة والاختبار لم يُشغَّلا على Postgres (لا psql في بيئة الإعداد): أول تشغيل لهما في CI db-tests بعد الدفع؛ إعادة تطبيق الهجرة مرتين لم تُجرَّب؛ بذور الاختبار (participants وfixture_predictions تحت replica) على افتراض أعمدتها كما في اختبار 195؛ لم يُقرأ بعد: مسارات `/owner/*` وتبويبات الصفحة الرئيسية وscheduler وcomposition_root (قبل 416 و417 و419) | NK413 |
| 414 | قُرئت من الشجرة: `weekly_league_policy.dart` (حدود الأسبوع)، و`competition_season.dart` (فتح الشهر 21:00 UTC)، و`fixture_leaderboard.dart` (الترتيب)، و`month_final_board.dart` و`auto_crown_months.dart` (التعادل)، و`postgres_fixture_totals_reader.dart` (الجمع بالمشارك)، و`0002_competition.sql` (`participants_season_user_uniq`: مشارك لكل لاعب في كل شهر)؛ الرقعة جُرِّبت مرتين على نسخة من الشجرة | الكود لم يُترجَم ولم تُشغَّل اختباراته (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ لم يُقرأ بعد لـ415: كيف تُستثنى المباريات المخفية والتجريبية بوقت الركلة، وأي جدول يربط المباراة بوقتها؛ كاسر التعادل بقواعد المالك (2026-12-04) لم يُراجَع معه افتراض أن الأسبوع ينسب إلى شهر يوم أحده | NK414 |
| 415a | قُرئت من الشجرة: `week_readers.dart` (منفذا القراءة) و`week_board.dart` (`WeekPlayerTotals.of` وشروط مجاميعه) و`week_final_board.dart` (كيف يُستهلك المنفذان) و`postgres_fixture_totals_reader.dart` وملف اختباره (الجمع والاستثناءات ونمط الاتصال الوهمي) و`0002_competition.sql` (`participants.user_id` وفهرسه، و`seasons.created_at`) و`0012` و`0098` (`fixture_schedules.kickoff_at` و`hidden_at` و`is_test`) و`0049` (فهرس وقت الركلة) و`application.dart` (تصدير المنفذين)؛ حُسم بذلك ما كان معلّقاً في صف 414: المباراة المخفية والتجريبية تُستثنى بـ`sch.hidden_at IS NULL AND NOT sch.is_test` ووقت الركلة في `competition.fixture_schedules.kickoff_at` | الاستعلامان لم يُنفّذا على Postgres (لا psql ولا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز، وأول تشغيل حقيقي بعد نشر الخادم؛ مشارك «آخر شهر» يُختار بـ`competition.seasons.created_at` الأحدث (لم يُراجَع معه أن المواسم تُنشأ بترتيب الأشهر)؛ لم يُقرأ بعد لـ415b: `month_champion_repository.dart` و`postgres_month_champion_repository.dart` و`month_podium_repository.dart` و`postgres_month_crown_store.dart` | NK415a |
| 415b | قُرئت من الشجرة: `0231_week_contest.sql` (أعمدة الجداول الثلاثة وقيودها وفهارسها وأسماء قيود الحراس)، و`month_champion_repository.dart` و`month_podium_repository.dart` و`month_crown_store.dart` ومحوّلاتها الثلاثة واختبار مستودع الشهر (نمط الاتصال الوهمي، و`Uint8List` للصورة، وربط الرفض باسم القيد)، و`postgres_connection.dart` (`runInTransaction` تتراجع عند `Err` وتعيد الخطأ كما هو)، و`week_window.dart` (`key` و`tryParse`)، وأن أسماء الأصناف الجديدة غير مستعملة في الشجرة | الكود والاختبارات لم تُترجَم ولم تُشغَّل (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ الاستعلامات لم تُنفَّذ على Postgres؛ ربط الرفض بأسماء القيود (`refusalOf`) مختبَر بالاسم فقط لأن `ServerException` لا يُبنى في الاختبار، وأن `constraintName` يرجع باسم الفهرس الفريد عند تسابق تتويجين لم يُجرَّب؛ لا معاملة واحدة تشمل البطل والمنصة: استبدال البطل بلاعب على المنصة يرفضه الحارس، فعلى 417 أن يُخلي مركزه أولاً (`WeekPodiumRepository.replace`) ويقرر ترتيب الخطوتين؛ حالة الأسبوع للتتويج التلقائي (المنتظر والمؤجل وإعادة الاحتساب) لا منفذ لها بعد (الهجرة 0231 بلا دالة لها؛ تُقرأ وتُصمَّم قبل 416) | NK415b |
| 415c | قُرئت من الشجرة: `cached_leaderboard_readers.dart` (`_TtlCache` الخاص بالملف و`CachedFixtureTotalsReader` وتفرّد المفتاح بترتيب المباريات)، و`read_coalescer.dart`، و`cached_leaderboard_readers_test.dart`، و`week_readers.dart` (المنفذان)، و`composition_root.dart` (تتويج الشهر يبني `MonthFinalBoard` فوق `PostgresFixtureTotalsReader` المباشر، والمجاميع المؤقتة `fixtureTotals` للعرض وحده)، وأن `cached_leaderboard_readers.dart` مُصدَّر من `infrastructure.dart` | الكود والاختبارات لم تُترجَم ولم تُشغَّل (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ لا ربط في composition root بعد (يأتي مع 416 للتتويج التلقائي ومع 418 لمسارات اللاعب): **تتويج الأسبوع يقرأ `PostgresWeekFixtureReader` و`PostgresWeekTotalsReader` المباشرين، والمؤقتان لعرض الترتيب وحده**، وإلا قد يُتوَّج بمجاميع عمرها حتى 30 ثانية قبل آخر مباراة سُجّلت | NK415c |
| 416 | قُرئت من الشجرة: `auto_crown_months.dart` و`month_crown_scheduler.dart` ونمط ربطها في `composition_root.dart` (الباني `_` و`forTesting` والحقل والبناء) و`0199` (دوال حالة الشهر) و`0231` (الجداول والحراس والمفتاح) و`week_final_board.dart` و`week_board.dart` و`week_window.dart` ومنافذ 415b و`postgres_week_readers.dart` (شرط المباراة الظاهرة غير التجريبية) و`owner_switches.dart` و`owner_switch_stop.dart` (switch شامل يتطلب حالة جديدة) و`phased_timer.dart` (حُسب الطور 10 فلا يتقاطع مع أي مجدول في اختبار الأطوار) | الكود والاختبارات لم تُترجَم ولم تُشغّل (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ استعلامات `PostgresWeekCrownStore` لم تُنفَّذ على Postgres، وتكرار المعامل المسمّى `@from_at` داخل جملة واحدة لم يُجرَّب مع حزمة postgres هنا؛ لم يُقرأ بعد: مسارات `/owner/*` (417) | NK416 |
| 417a | قُرئت من الشجرة: منافذ `WeekChampionRepository` و`WeekPodiumRepository` و`WeekCrownStore` و`auto_crown_weeks.dart` و`week_final_board.dart` و`get_week_board.dart` و`week_board.dart` (`levelForCrown`) و`week_window.dart` و`crowning_guard.dart` (المالك يتوّج يدوياً والمفتاح مطفأ) و`owner_hidden_accounts.dart` (نمط `_ownerOnly`) و`admin_set_champion_photo.dart` (`validateAvatar`) و`PostgresWeekPodiumRepository.replace` (أرشفة ثم إدراج في معاملة واحدة، وقائمة فارغة مقبولة) وحراس `0231` للمنصة (البطل ليس على المنصة، والأسبوع متوَّج، واللاعب لعب) وربط `ErrorKind` بالحالة في `error_envelope.dart` (invariant 409 وvalidation 400) | الكود والاختبارات لم تُترجَم ولم تُشغَّل (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ إدراج مركز واحد بلا الآخر في `week_podium` لم يُجرَّب على Postgres؛ المنصة المُعاد حجزها تفقد صورة تتويجها (لأن المنفذ يستبدل المنصة كلها ولا يؤرشف مركزاً واحداً)؛ لا منصة للأسبوع الذي يتوّجه المالك بعد نافذة الأيام الثلاثة؛ `week.not_started` خطأ تحقق (400) كما في `GetWeekBoard` لا 409 كما كُتب في مسودة المسارات السابقة؛ مسودة المسارات والـDTOs من الجلسة السابقة غير موجودة في الشجرة ولم تُطبَّق بعد | NK417a |
| 417a2 | قرار المالك 2026-12-05 «كالشهر»؛ قُرئت من الشجرة: `admin_crown_month_champions.dart` (الشهر المتوَّج نهائي `champion.already_crowned`، ولا يُختار إلا متعادل مع الأول `champion.not_first`) و`month_podium.dart` (المنصة تُثبَّت مرة واحدة من اللوحة ولا تتغير) و`WeekBoard.leaders` | الكود والاختبارات لم تُترجَم ولم تُشغَّل (لا Dart في بيئة الإعداد)؛ فحص `champion.fixtures_unscored` (مباريات بلا نتيجة، مع تأكيد المشرف) لم يُنقل إلى الأسبوع: المالك يرى حالة الأسبوع في صفحته؛ الأسبوع الذي يتوّجه المالك بعد ثلاثة أيام بلا منصة | NK417a2 |
| 417b | قُرئت من الشجرة: `owner_weeks.dart` (أصناف `OwnerWeekSummary` و`OwnerWeekDetail`) و`week_champion_repository.dart` و`week_podium_repository.dart` و`week_crown_store.dart` (`WeekCrownState`) و`week_board.dart` (`WeekBoardEntry` و`WeekBoard.rank`) و`week_window.dart` (`key` و`startAt` و`endAt`) و`champion_dto.dart` و`champion_dto_mapper.dart` (نمط الشهر: روابط الصور وقارئات الجسم) و`owner_h2h_cup_dto.dart` ومحوّله (نمط صفحة المالك) و`avatar_url.dart` | الكود والاختبارات لم تُترجَم ولم تُشغَّل (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ صيغة رابط الصورة `/weeks/{الأسبوع}/photos/{اللاعب}` قرار هذا السكربت على نمط الشهر ولا مسار يخدمها بعد (418)؛ `supersededAt` باقٍ في `OwnerWeekChampionDto` لأن `historyOf` تردّ المؤرشف، ولا يُنتج الآن لأن لا استبدال؛ لم يُقرأ بعد لـ417c: `apps/server/routes/owner/` و`owner_gate.dart` و`owner_path.dart` وقراءة جسم الصورة الخام وحدّه في مسار صورة الشهر وربط composition root | NK417b |
| 417c | قُرئت من الشجرة: `routes/owner/_middleware.dart` (البوابة على الشجرة كلها) و`h2h-cup/picks/index.dart` (نمط قراءة المالك) و`crests/teams/[teamId]/index.dart` (الحقل الفارغ يردّ 503، وقراءة الجسم المحدودة) و`admin/champions/[id]/index.dart` و`admin/champions/[id]/photos/[userId]/index.dart` (نمط الشهر: الجسم والصورة وترويسة النوع) و`composition_root.dart` (الباني `_` و`forTesting` والحقل وبناء `autoCrownWeeks`) و`owner_week_dto_mapper.dart` و`owner_weeks.dart` و`competition_route_harness.dart` (`wireContext` و`FixedClock`) و`error_envelope.dart` | الكود والاختبارات لم تُترجَم ولم تُشغَّل (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ بناء `ownerWeeks` الإنتاجي على مستودعات Postgres لم يُجرَّب؛ `owner_gate.dart` نفسه لم يُقرأ (قُرئ استعماله في `_middleware.dart` فقط)؛ مسودة الاختبار من الجلسة السابقة توقعت `week.not_started` لأسبوع ما زال جارياً، والصحيح `409 week.not_over` (`week.not_started` للأسبوع الذي لم يبدأ) فصُحّح وأُضيفت حالتان؛ مسار خدمة الصورة للقراءة (418) لم يُكتب | NK417c |
| 417d | قُرئت من الشجرة: مسارات `routes/owner/weeks/` الأربعة (الطرق والأجسام والرموز) و`owner_weeks_dto.dart` (البناؤون و`fromJson` و`OwnerWeekCrownDto`) و`admin_api.dart` (نمط `ownerAudit` و`crownChampions` و`setChampionPhoto`) و`api_transport.dart` (`getObject` و`postObject` و`postBytes`) و`champions_api_test.dart` و`owner_audit_api_test.dart` و`mock_transport.dart` | الكود والاختبار لم تُترجَم ولم تُشغَّل (لا Dart في بيئة الإعداد): `dart format` و`analyze` والاختبارات على الجهاز؛ لا مستهلك في `apps/mobile` بعد (418 وواجهة الإدارة)؛ ترميز `Uri.encodeComponent` للأسبوع واللاعب في المسار لم يُختبر بمدخل فيه رموز خاصة | NK417d |

### تصميم 0231 كما نُفِّذ (413)
- `competition.week_champions`: `id` (identity)، `week_start` (تاريخ الاثنين بتوقيت الرياض، قيد isodow = 1)، `user_id`، `points`، `exact_count`، `decided_count`، `source` (`auto` أو `owner`)، `reason` (إلزامي من 1 إلى 500 حرف لـ`owner` وممنوع لـ`auto`)، `crowned_at`، `crowned_by` (التتويج التلقائي يسجّل معرّف المالك كما في AutoCrownMonths)، `superseded_at`، `superseded_by`، وأعمدة الصورة كالشهر. لا عمود جائزة ولا `referral_points` (نقاط الدعوة لا تُنسب إلى أسبوع بوقت ركلة).
- صف نشط واحد لكل أسبوع (فهرس فريد جزئي `where superseded_at is null`). الاستبدال: يُحدَّث القديم بـ`superseded_at` و`superseded_by` ثم يُدرج الجديد بـ`source = 'owner'` وسببه، في معاملة واحدة وبهذا الترتيب. المؤرشف نهائي (حتى صورته)، والنشط لا تتغير فيه إلا الصورة، ولا حذف أبداً.
- `week_podium`: المركز 2 أو 3، صف نشط واحد لكل مركز ولكل لاعب بالقاعدة نفسها. لا منصة قبل بطل نشط، ولا البطل النشط على المنصة، ولا يُتوَّج لاعب على منصة نشطة قبل أرشفة مركزه.
- `week_crown_notices`: المفتاح `(week_start, kind, signature)` والأنواع `crowned` و`tie` و`changed` و`empty` و`held`.
- `competition.week_played(week, user)`: هل تنبأ اللاعب في مباراة ظاهرة غير تجريبية تقع ركلتها داخل أسبوع الرياض؟ والحارس يرفض أسبوعاً لم يبدأ ولاعباً لم يشارك.
- مفتاح المالك `week_crowning` (مفعّل افتراضياً كبقية المفاتيح)، والقيد موسّع من شكل 0225 فتبقى المفاتيح الستة.
- سجل المالك: كل خطوة تحت `/owner` يسجّلها الخادم في `admin.owner_audit_log` (0219) فلا جدول سجل جديد.
- التعادل على الصدارة: الحساب الأقدم ثم إبلاغ المالك (بند 4 من التصميم) يُنفَّذ في الخادم (416)، لا في قاعدة البيانات.

### تصميم 414 كما نُفِّذ
- **تصحيح للمسودة:** لكل لاعب مشارك في كل شهر (`participants_season_user_uniq` في 0002)، و`PostgresFixtureTotalsReader` يجمع بالمشارك. أسبوع يعبر شهرين كان سيُظهر اللاعب سطرين لو رُتِّب بـ`rankTotals` مباشرة. لذا يُرتَّب الأسبوع بـ`WeekBoard.rank` (في domain) على مجاميع **بحسب اللاعب** يقرؤها منفذ جديد `WeekTotalsReader.totalsByUser`، وتُقرأ المباريات بوقت الركلة عبر `WeekFixtureReader.fixturesBetween`. على 415 أن ينفّذهما بـSQL يجمع بـ`p.user_id`، ويختار مشارك آخر شهر للاسم والصورة، ويستثني الحساب الموقوف والمخفي والمباراة المخفية والتجريبية كما يفعل `PostgresFixtureTotalsReader`.
- `WeekWindow`: الاثنين 00:00 إلى الاثنين التالي بتوقيت الرياض (21:00 UTC)، وينسب الأسبوع إلى شهر يوم أحده. منه `tieBreakSpan`: الشهر السابق كاملاً للأسبوع الأول من الشهر، وللأسابيع التالية الشهر الحالي من أوله إلى اثنين الأسبوع. الشهر السابق يشمل أيامه المشتركة مع الأسبوع (30 نوفمبر مثلاً) كما طلب المالك.
- `WeekBoard`: الترتيب نقاط الأسبوع ثم الدقيقة ثم الاتجاه الصحيح ثم نقاط ما قبل الأسبوع ثم الحساب الأقدم ثم معرّف المستخدم. `levelForCrown` على الأربعة الأولى، ويطبّق التتويج (416) الأقدم ثم المالك. عدد التوقعات لا يكسر التعادل.
- `GetWeekBoard`: الأسبوع الحالي إن لم يُذكر، ويرفض أسبوعاً لم يبدأ (`week.not_started`) وتاريخاً مشوّهاً (`week.start_malformed`) ويوماً ليس اثنين (`week.not_monday`). يقبله أي لاعب مسجَّل (لا موسم فيه ليُشترط العضوية).

### تصميم 415b كما نُفِّذ
- المنافذ في application (`ports/week_champion_repository.dart` و`week_podium_repository.dart` و`week_crown_notice_store.dart`) ومحوّلاتها في `packages/infrastructure/lib/src/leaderboard/`، والتصدير من الحزمتين. الأسبوع يُرسل بـ`WeekWindow.key` ويُقرأ نصاً (`to_char`) فلا يمسّه توقيت.
- **القراءة للنشط وحده** (`superseded_at IS NULL`) إلا `WeekChampionRepository.historyOf` التي تُعيد الأرشيف أيضاً من الأقدم. كتابة الصورة تستهدف الصفوف النشطة وحدها: الصف المؤرشف نهائي عند الـtrigger فلو بلغه التحديث لفشلت الجملة كلها.
- **الاستبدال** `WeekChampionRepository.replace`: أرشفة الصف النشط (`UPDATE ... RETURNING id`) ثم إدراج الجديد بـ`source = owner` وسببه، في معاملة واحدة وبهذا الترتيب؛ ولا صف نشط يعني `week.not_crowned` ولا يُكتب شيء. `WeekPodiumRepository.replace` تؤرشف كل أماكن المنصة النشطة ثم تضع المطلوبة (المنصة كلها دفعة واحدة، وتعيد استعمال `PodiumPlaceToSet`).
- رموز الرفض: `week.already_crowned` و`week.crown_too_early` و`week.player_not_in_week` و`week.player_on_podium` (invariant)، و`week.reason_required` (validation)، و`week.not_crowned`، و`week.podium_refused` لكل قيود `week_podium`؛ وغيرها يمرّ كما هو.
- `WeekCrownNoticeStore.noteOnce` على نمط `MonthCrownStore.noteOnce` (`ON CONFLICT DO NOTHING RETURNING`). الأنواع الخمسة في `WeekCrownNoticeStore.kinds`.
- **مفتوح لـ416 و417:** لا منفذ لحالة الأسبوع (المنتظر والمؤجل وإعادة الاحتساب) لأن 0231 بلا دالة لها؛ واستبدال البطل بلاعب على المنصة يحتاج إخلاء مركزه أولاً في معاملة منفصلة، فيبقى مكانه شاغراً إن فشلت الخطوة الثانية وتُعاد المحاولة.

### تصميم 416 كما نُفِّذ
- **حالة الأسبوع بلا هجرة:** 0231 بلا دوال حالة، فقرأتها `PostgresWeekCrownStore` باستعلامات بمعاملات مسمّاة هي دوال 0199 نفسها مقيّدة بوقت الركلة داخل الأسبوع بدل الموسم، وبالشرط نفسه لقارئي 415a (ظاهرة وغير تجريبية). المنفذ `WeekCrownStore` فيه `stateOf` (المنتظر والمؤجل وآخر نتيجة وما يحتاج إعادة احتساب وعدد المباريات) و`toRescore` و`resultsWrittenAfter`.
- **الأسابيع المنظورة:** المنتهية خلال ثلاثة أيام (`AutoCrownWeeks.dueWeeks`)، وتحسبها domain لا قاعدة البيانات؛ أسبوع بلا مباريات يُترك بصمت. **لا يُتوَّج أسبوع قبل اثنين 00:00 بتوقيت الرياض** ولو انتهت مبارياته قبله (كالشهر الذي لا يُتوَّج قبل نهايته).
- **التتويج** كالشهر: لا ينتظر مباراة قد تُلعب، ولا قبل خمس دقائق من آخر كتابة نتيجة؛ يعيد احتساب ما لم تكتمل نقاطه حتى 3 مرات ثم يُبلَّغ `champion.rescore_stuck`؛ الأول يُتوَّج بمصدر `auto` وبلا سبب باسم مقعد المالك، ثم تُثبَّت المنصة (الثاني والثالث بعد البطل) إن لم تكن مثبتة، ويُبلَّغ المالك مرة. التعادل (`WeekBoard.levelForCrown`) يحسمه الحساب الأقدم من `joinedAt` على اللوحة (لا قارئ أعمار)، فإن جُهل أو تساوى يُبلَّغ المالك مرة ولا يُتوَّج أحد.
- **بعد التتويج:** نتيجة كُتبت لاحقاً وغيّرت الأوائل الثلاثة تُبلَّغ مرة لكل ترتيب جديد (`changed`) دون تغيير شيء؛ وتتويج المالك (مصدر `owner`) قراره بسببه فلا يراجعه الخادم، وتُثبَّت له المنصة حوله.
- **المفتاح:** `OwnerSwitch.weekCrowning` (`week_crowning`): مطفأ يعني `held` ويُبلَّغ المالك مرة ولا إعادة احتساب ولا تتويج؛ مفتاح لا يُقرأ يفشل التشغيل ويُسجَّل؛ ظهر في شاشة المفاتيح بنصه؛ ويدخل `ownerSwitchPaused` لمسارات 417.
- **التتويج مباشرة بالمستودعات:** `AutoCrownWeeks` تستعمل `WeekChampionRepository.crown` و`WeekPodiumRepository.set` دون حالات استخدام مالك (تأتي في 417)؛ ورفض `week.already_crowned` عند تسابق مع المالك لا يُعدّ فشلاً.
- **التنفيذ:** مجدول `week_crown_scheduler.dart` بفاصل دقيقتين وطور 10 ثوانٍ وأول تشغيل بعد 4 دقائق، ومفتاح العمل `week-crown` في سجل الأخطاء (حرج). التتويج يقرأ القارئين المباشرين لا المؤقتين.
- **تنبيه نشر:** الأسبوع المنتهي خلال ثلاثة أيام قبل أول تشغيل للخادم سيُتوَّج تلقائياً عند أول دورة؛ لتفاديه يُطفأ المفتاح `week_crowning` من SQL Editor قبل الدفع.

- **الحالة الحالية:** آخر سكربت منفّذ: 417d (عميل `api_client`: `ownerWeeks` و`ownerWeek` و`crownOwnerWeek` و`setOwnerWeekPhoto` في `AdminApi`)؛ وقبله 417c (المسارات الأربعة `/owner/weeks` وحقل `ownerWeeks` في composition root واختبار المسارات)؛ وقبله 417b (DTOs المالك في `packages/contracts/lib/src/owner_weeks_dto.dart` ومحوّلها `apps/server/lib/http/owner_week_dto_mapper.dart`، بلا `OwnerWeekCrownedDto` ولا حقل `replaced`؛ والتتويج كالشهر: `OwnerWeeks.crown` بلا استبدال وتردّ `OwnerWeekDetail`). الخطوة التالية الدقيقة: 418 (مسارات اللاعب ومنها خدمة صورة التتويج). ما كُتب قبل هذا عن استبدال البطل وإخلاء مركزه من المنصة ملغى. مفتوح: الأسبوع الذي يتوّجه المالك بعد ثلاثة أيام من نهايته لا تُثبَّت له منصة تلقائياً (المجدول يرى ثلاثة أيام فقط)؛ و`WeekChampionRepository.replace` باقٍ في المنفذ بلا مستعمل. قبل نشر الخادم: تطبيق `0231` يدوياً من SQL Editor.
