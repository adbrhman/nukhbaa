# خطة: رفع شعار الفريق من لوحة المالك (395 إلى 401)

ملحق القسم 12 من `docs/handoff/owner-audit-plan.md`. البروتوكول: `docs/agent-script-protocol.md`. القالب: `docs/handoff/fix-section-template.md`.
تحلّ هذه الخطة محل خطة العشر مجموعات وكأس النخبة (حُذفت بقرار المالك 2026-12-02).

الحالة: القرارات الهندسية محسومة (انظر القسم أدناه)؛ 395 تم (هجرة `0230` واختبارها وحفظ هذه الخطة، علامة `NK395`)؛ 396 تم (حقل `teams` في `CrestManifestDto`، علامة `NK396`)؛ 397a تم (منفذا `TeamCrestLinks` و`CrestFileUploader` و`TeamCrestPath`، علامة `NK397a`)؛ 397b تم (حالة الاستعمال `UploadTeamCrest`، علامة `NK397b`)؛ 397c تم (`GetCrestManifest` يُرجع `teams` ويدخلها في `version`، علامة `NK397c`)؛ 398a تم (تنفيذ `TeamCrestLinks` على Postgres، علامة `NK398a`)؛ 398b تم (تنفيذ `CrestFileUploader` فوق `SupabaseCrestFiles`، علامة `NK398b`)؛ 399a تم (تركيب المنفّذ في `composition_root.dart` و`teams` في `GET /crests`، علامة `NK399a`)؛ 399b تم (نقطة الرفع `POST /owner/crests/teams/{teamId}`، علامة `NK399b`)؛ 400 تم (`uploadTeamCrest(teamId, bytes)` في `api_client`، علامة `NK400`)؛ 401a تم (`ClubCrests` يحمل `teams` والهوية تحمل `crestTeamId`، علامة `NK401a`)؛ 401a2 تم (`TeamLogo` يرسم شعار الفريق المرفوع، علامة `NK401a2`)؛ 401b1 تم (محوّل الصورة إلى PNG ≤256 ك.ب، علامة `NK401b1`)؛ 401b2a تم (قائمة الفرق بلا شعار في تبويب الشعارات، علامة `NK401b2a`)؛ 401b2b تم (واجهة رفع شعار الفريق، علامة `NK401b2b`)؛ 401c تم (التوثيق الختامي، علامة `NK401c`)؛ لا سكربت بعد: بقي تطبيق `0230` والدفع وتجربة الهاتف. آخر تحديث للخطة 2026-12-03 بعد 401c.

## استئناف الجلسة (للجلسة الجديدة من أي حساب)

1. ارفع هذا الملف مع zip حديث، وابدأ بالقراءة لا بالذاكرة.
2. افحص: `git log --oneline -3` وآخر أسطر `docs/checkpoints/session-log.md` (علامة `NK395`، ثم أي علامة لاحقة). آخر سكربت مُلتزَم هو آخر علامة موجودة.
3. آخر علامة `NK` في session-log هي آخر سكربت مُلتزَم؛ ابدأ من التالي في الجدول. (إن غابت `NK395` فسكربت 395 لم يُشغَّل بعد: أعد تسليمه.)
4. سلّم السكربت التالي من الجدول فقط، واحداً في كل رد. لا تُعد عمل ما نُفِّذ.
5. حدّث عمود «الحالة» في الجدول وسطر «الحالة الحالية» في القسم 9 مع كل سكربت.

## قاعدة حجم السكربت (لئلا ينتهي رصيد الجلسة)

- سكربت واحد = طبقة واحدة، حتى 4 ملفات، ونحو 150 سطراً متغيّراً، وكل سكربت مُجتاز (`dart analyze` والاختبارات) بمفرده.
- تجزئة بالحروف (`397a`، `397b`) على نمط `362a/362b`؛ لا يُقسَّم سكربت دون حاجة، ولا يُجمع سكربتان في رد.
- التغيير الإضافي (حقل اختياري، منفذ جديد) يسبق ما يعتمد عليه، فلا ينكسر الترجمة بين سكربتين.
- قراءة الملفات في كل سكربت تقتصر على ما يلمسه؛ الحقائق أدناه تغني عن إعادة المسح.

## قرارات المالك

- الصلاحية: المالك فقط، والفرض في الخادم (بوابة المالك: `404` لغيره، كما في `/owner/crests`).
- الخيار 1: ربط معرّف الفريق بشعاره على الخادم (جدول `media.team_crest_links`)، والملف PNG حتى 256 ك.ب.
- المصدر: صورة من معرض الهاتف. النطاق: أي فريق بلا شعار.
- لا مساس بالنقاط ولا السجل ولا الترتيب. لا حذف صفوف؛ الرفع الجديد يستبدل الشعار السابق.
- لا تبعيات جديدة، ولا تغيير معماري دون موافقة.

## حقائق مؤكدة من الشجرة (zip عند 394)

- مصدر الشعارات: `media.club_crests` (الهجرة `0210_club_crests.sql`)؛ الـslug بالنمط `^[a-z0-9]+(-[a-z0-9]+)*$`، ومسار الملف `clubs/<slug>.<8 hex>.png`، والسلة العامة `crests` (PNG فقط، 262144 بايت). `media.crest_events.action` يقبل حالياً hidden/shown/deleted/clubs_on/clubs_off (و`0230` تضيف `uploaded`).
- القراءة: `GET /crests` في `apps/server/routes/crests/index.dart` يبني `CrestManifestDto(version, clubsEnabled, crests)` من `GetCrestManifest` (`packages/application/lib/src/media/club_crests.dart`)؛ والـDTO في `packages/contracts/lib/src/crest_dto.dart` (`schema_version` 1، ويتسامح مع المفاتيح الناقصة).
- المنافذ: `CrestCatalog` و`CrestFileEraser` في `packages/application/lib/src/media/ports/crest_catalog.dart`؛ التنفيذ `packages/infrastructure/lib/src/media/postgres_crest_catalog.dart` و`supabase_crest_files.dart` (وفوقه `SupabaseStorageImageStore.put(path, bytes, mime)` في `support/supabase_image_store.dart`).
- المالك: `OwnerCrests` يفرض `_ownerOnly`؛ المسارات `apps/server/routes/owner/crests/index.dart` و`[slug]/index.dart` (علامة `NK287_01`)؛ التركيب في `apps/server/lib/composition/composition_root.dart` (`getCrestManifest` و`ownerCrests`).
- عرض الشعار في التطبيق: يُحلّ **بالاسم** حالياً: `resolveTeamIdentity` في `apps/mobile/lib/features/competition/team_identity.dart` يستعمل `teamCrestSlug(name)`؛ و`TeamLogo` يرسم `crestSlug` عبر `ClubCrestScope.imageOf`؛ ومن بلا شعار يظهر له القرص الاحتياطي. `ClubCrests` (`apps/mobile/lib/core/crests/club_crests.dart`) يتحقق من الملف: توقيع PNG وحجم أقصى (`isCrestFile`) واسم `<slug>.<8 hex>.png`.
- الرفع: `image_picker ^1.2.0` موجود في `apps/mobile/pubspec.yaml` (سابقة الاستعمال: `champion_admin_section.dart`)؛ و`_transport.postBytes` في `api_client` (سابقة: `replySupportImage` في `admin_api.dart`). شاشة المالك الحالية: `apps/mobile/lib/features/admin/screens/sections/club_crests_section.dart`. لا حاجة لتبعية جديدة.
- لا `crypto` مباشرة في أي `pubspec`، (موجودة انتقالياً فقط في `pubspec.lock`): لا sha256 متاح دون إضافة تبعية.

## قرارات هندسية محسومة (2026-12-02، بتفويض المالك: «اختر الأفضل في كل الأحوال»)

لا تُعاد مناقشتها في الجلسات اللاحقة إلا إن ظهر في الشجرة ما ينقضها.

1. **المنافذ:** منفذان جديدان `TeamCrestLinks` و`CrestFileUploader` بدل تعديل `CrestCatalog`. السبب: التعديل يكسر كل منفِّذ ووهمي قائم ويُلزم سكربتاً كبيراً غير مُجتاز في منتصفه، والإضافة تُبقي كل سكربت مُجتازة وتفصل الربط عن إدارة شعارات الأندية. شرط: كتابة الربط وصف الشعار وحدث `uploaded` في عبارة واحدة كما في `CrestCatalog`.
2. **لاحقة الـ8 hex:** FNV-1a (32 بت) على بايتات الملف، تُحسب في 397a وتُوثَّق. البدائل مرفوضة: sha256 يحتاج `crypto` وهي انتقالية فقط (تبعية جديدة ممنوعة ويكسر lint)، والعشوائية تفقد ثبات المسار عند إعادة رفع الملف نفسه. العميل لا يتحقق إلا من النمط. يتأكد 396 أن قيود `0230` لا تشترط sha256.
3. **التحويل إلى PNG:** في الجهاز بـ`dart:ui` (تصغير حتى 256 ك.ب مع بقاء الشفافية) في 401b. البدائل مرفوضة: التحويل في الخادم يحتاج حزمة صور جديدة، وقبول JPEG يغيّر عقد `0210` (السلة وتوقيع `isCrestFile`). والخادم يعيد التحقق من التوقيع والحجم ولا يثق بالواجهة.
4. **الأسبقية:** الربط بمعرّف الفريق يغلب الحلَّ بالاسم في 401a: أدقّ (المعرّف لا يلتبس) ويتيح للمالك تصحيح شعار خاطئ.
5. **صيغة الرفع:** بايتات خام عبر `postBytes` (سابقة `replySupportImage`، الهجرة 0188) لا JSON/base64: أصغر وأبسط وبلا تبعية.

## ما سلّمه 395 (هجرة `0230_team_crest_links.sql`)

- `media.team_crest_links`: `team_id` (مفتاح أساسي، يشير إلى `football_data.teams(id)` ويُحذف الصف بحذف الفريق)، `object_path` (فريد)، `byte_size` (من 1 إلى 262144)، `uploaded_at`، `uploaded_by` (إلى `identity.users`، `ON DELETE SET NULL`). صف واحد لكل فريق، والرفع الثاني يستبدله (`ON CONFLICT (team_id) DO UPDATE` في 398a).
- مسار الملف: `teams/<team_id>.<8 hex صغيرة>.png`، والقيد `team_crest_links_path_check` يربط المسار بمعرّف الصف نفسه، فلا ربط بملف فريق آخر ولا بمسار `clubs/`. اللاحقة نمط فقط (8 hex)، فلا تشترط sha256.
- `media.crest_events`: عمود جديد `team_id` (اختياري، `ON DELETE SET NULL` فيبقى السجل)، والقيد `crest_events_action_check` يقبل `uploaded` فوق الخمسة القديمة، والقيد `crest_events_uploaded_slug_check` يمنع `slug` في حدث الرفع. حدث الرفع: `slug` فارغ و`team_id` معبّأ و`reason` غير فارغ (قيد `0210`).
- الجدول للخادم فقط (RLS مفعّل، لا منح لـ`anon` ولا `authenticated`)، والسلة هي `crests` نفسها (0210).
- الاختبار `supabase/tests/0230_team_crest_links_test.sql` فيه دالة `pg_temp.upload`، وهي العبارة الواحدة (الربط واستبداله والحدث) التي سينفّذها 398a: انسخها نصّاً لا من الذاكرة.
- لم يُشغَّل SQL في بيئة الإعداد (لا PostgreSQL): تُجرَّب الهجرة والاختبار على CI (`db-tests`) عند الدفع. وإعادة التشغيل آمنة بالبناء (`if not exists` و`drop constraint if exists`) لا بالتجربة.

## ما سلّمه 396 (حقل `teams` في `CrestManifestDto`)

- `packages/contracts/lib/src/crest_dto.dart`: `teams` خريطة اختيارية من معرّف الفريق إلى رابط شعاره المرفوع، افتراضها `{}`. تُقرأ بتسامح (مفتاح ناقص أو قيمة غير نصية تُهمَل)، ولا تُكتب في `toJson` إلا إن لم تكن فارغة، فتبقى حمولة `GET /crests` الحالية كما هي حرفاً بحرف و`schema_version` 1. أُخرج تحليل الخريطة إلى `_stringMap` لـ`crests` و`teams` معاً.
- لا يقرأ الحقل ولا يملؤه أي كود بعد: 397c تدخله في `version`، و399a يملؤه في المسار، و401a يقرؤه في التطبيق.

## ما سلّمه 397b (حالة الاستعمال `UploadTeamCrest`)

- `packages/application/lib/src/media/upload_team_crest.dart`: `call({principal, teamId, bytes})` يُرجع `Result<String>` هو مسار الملف (`teams/<id>.<8 hex>.png`). الترتيب: بوابة المالك (`admin.owner_only`، وفشل القراءة يرفض) ثم معرّف الفريق (`TeamRef.tryParse`) ثم توقيع PNG (`crest.not_png`، والفارغ منه) ثم الحجم (`crest.too_large` فوق 262144) ثم `CrestFileUploader.put` ثم `TeamCrestLinks.upload`، و`Ok(false)` منه يعود `crest.team_not_found`.
- الملف يُخزَّن قبل الربط، فلا ربط لملف غائب إن فشل التخزين. ثمنها: فريق غير موجود أو فشل الربط يترك ملفاً يتيماً في السلة (لا ضرر، ولا تحذف هذه الحالة منفذ مسح). كذلك الملف القديم عند الاستبدال يبقى في السلة بلا ربط (مسحه خارج نطاق هذه الخطة).
- سبب حدث `uploaded` ثابت (`UploadTeamCrest.eventReason`) لأن المسار القادم (399b) بايتات خام بلا حقل سبب، وقيد `0210` يشترط سبباً غير فارغ.
- لا `crypto` ولا ساعة: اللاحقة من `TeamCrestPath` (397a)، و`uploaded_at` تضعه القاعدة.

## ما سلّمه 397c (`GetCrestManifest` يُرجع `teams`)

- `packages/application/lib/src/media/club_crests.dart`: `CrestManifest.teams` (معرّف الفريق `TeamRef.value` إلى رابط ملفه `<baseUrl><objectPath>`، افتراضها `{}`)، و`GetCrestManifest` يأخذ `teamLinks` (`TeamCrestLinks`) اختيارياً فلا ينكسر مستدعٍ قائم.
- تتبع `teams` مفتاح شعارات الأندية وعنوان السلة: إن أُطفئت شعارات الأندية (`clubs_off`) أو غاب العنوان فلا `teams` ولا قراءة للربط. هذا اختيار صغير في السكربت لم تنصّ عليه الخطة (مفتاح الأندية أداة المالك عند شكوى ناد، والشعار المرفوع غالباً شعار ناد)؛ وإن أراد المالك غيره فهو سطر واحد في `GetCrestManifest`.
- فشل قراءة الربط يفشل البيان كله (الخطأ نفسه من المنفذ) ولا يُرجع `teams` فارغة: الفارغة تُسقط شعارات الفرق من الهواتف عند عطل عابر، كما يُسقط التطبيق ما غاب عن البيان للأندية.
- `version`: بعد سطور الأندية سطر `team:<id>=<url>` لكل فريق مرتّباً بالمعرّف. بلا شعارات مرفوعة يبقى نص `version` كما كان حرفاً بحرف (يثبّته الاختبار بنسخة FNV-1a مكتوبة فيه)، فلا تعيد الهواتف التنزيل بلا حاجة؛ والرفع الثاني لفريق يغيّر مساره (لاحقة جديدة) فيتغيّر `version`.
- لم يُمسّ `composition_root.dart` ولا `GET /crests` ولا الـDTO: 399a يمرّر `teamLinks` (بعد تنفيذه في 398a) ويكتب `teams` في الـDTO، و401a يقرؤه في التطبيق.

## ما سلّمه 398a (`PostgresTeamCrestLinks`)

- `packages/infrastructure/lib/src/media/postgres_team_crest_links.dart` (ومصدَّر من `infrastructure.dart`): ينفّذ `TeamCrestLinks` فوق `media.team_crest_links`.
- `upload` تنفّذ العبارة الواحدة منقولةً برمجياً من `pg_temp.upload` في `supabase/tests/0230_team_crest_links_test.sql` (تغيّرت أسماء الوسائط وحدها: `@team` و`@path` و`@size` و`@by` و`@reason`)، فتكتب الربط واستبداله وحدث `uploaded` معاً. تُرجع `Ok(true)`؛ وخرق مفتاح `team_crest_links_team_fkey` (فريق غير موجود) يصير `Ok(false)`؛ وأي خطأ آخر، ومنه مفتاح المستخدم الرافع، يبقى خطأً عابراً؛ وعبارة لم تُرجع صفاً `media.row_corrupt` لا «فريق غير موجود».
- `links()` تُقرأ مرة وتُحفظ 5 دقائق مثل `PostgresCrestCatalog` (كل بدء للتطبيق يمرّ بـ`GET /crests`)، وتُسقَط بكل رفع عبر هذا المنفِّذ فيظهر الشعار الجديد في بدء التطبيق التالي على هذا الخادم، وعلى خادم آخر خلال المدة. الصف التالف `media.row_corrupt`.
- ما لا يغطيه الاختبار الهرمتي: تحويل `ServerException` إلى `Ok(false)` (لا بانٍ عام له، كما في `PostgresFavoriteTeamRepository`). القيد واسمه يثبّتهما اختبار SQL (`a team that does not exist`) على CI، ويُجرَّب الباقي باليد على قاعدة حقيقية بعد تطبيق `0230`.
- لم يُمسّ `composition_root.dart`: 399a يركّب المنفِّذ ويمرّره لـ`GetCrestManifest` و`UploadTeamCrest`.

## ما سلّمه 398b (`CrestFileUploader` فوق `SupabaseCrestFiles`)

- `packages/infrastructure/lib/src/media/supabase_crest_files.dart`: `SupabaseCrestFiles` صار ينفّذ `CrestFileEraser` و`CrestFileUploader` معاً، و`put(objectPath, bytes)` تُرسل إلى `SupabaseStorageImageStore.put` بنوع `image/png` ثابت (السلة `crests` تقبل PNG وحده منذ `0210`، وحالة الاستعمال تحقّقت من التوقيع قبلها).
- المتحكم بالتخزين هو `SupabaseStorageImageStore.put` كما هو لا جديد فيه: `x-upsert: true` (الرفع الثاني لنفس المسار يستبدل) و`cache-control: max-age=31536000` (آمن لأن المسار يحمل لاحقة محتواه، فالشعار الجديد مسار جديد). الفشل `storage.refused` أو `storage.unreachable` عابران كما في بقية المخزن.
- الاختبار `packages/infrastructure/test/media/supabase_crest_files_test.dart` (جديد) بـ`MockClient`: الرفع إلى `object/crests/<مسار>` بمفتاح الخادم و`image/png` والبايتات كما هي، والرفض وانقطاع الشبكة، وبقاء المسح على حاله (`DELETE` إلى السلة `crests`)، وغياب المحوّل بلا المفتاح أو المشروع.
- لم يُمسّ `composition_root.dart`: الموضع الوحيد الذي يبني `SupabaseCrestFiles` هو `ownerCrests.files` (مع بديله `_UnwiredCrestFiles` لمن لا مفتاح له، وهو ينفّذ `CrestFileEraser` وحده)؛ 399a يركّب منفّذاً للرفع بالمفتاح نفسه، ويُقرَّر هناك ما يفعله من لا مفتاح له (الأرجح خطأ عابر لا إنجاح وهمي).

## ما سلّمه 399a (التركيب و`teams` في `GET /crests`)

- `apps/server/lib/composition/composition_root.dart`: مثيل واحد لـ`PostgresTeamCrestLinks` (`teamCrestLinks`) يشترك فيه البيان والرفع ليسقط المحفوظ بكل رفع؛ `GetCrestManifest` يأخذه في `teamLinks`، وحقل جديد `uploadTeamCrest` (اختياري في البانيين `_` و`forTesting`) يبني `UploadTeamCrest` بـ`OwnerInbox` كما في `ownerCrests` و`SupabaseCrestFiles.fromEnv` والربط نفسه.
- بلا `NUKHBA_SUPABASE_SERVICE_KEY` أو المشروع: بديل `_UnwiredCrestUploader` يرفض الرفع بخطأ عابر `storage.unavailable` (مثل `_UnwiredCrestFiles` للمسح)، لا إنجاح وهمي. وبلا عنوان السلة (مشروع غائب) يبقى `teams` فارغاً كما قرر 397c.
- `apps/server/routes/crests/index.dart`: الـDTO يُملأ بـ`teams: manifest.teams`، وهو لا يُكتب في `toJson` إن كان فارغاً (396)، فحمولة من لا شعار مرفوع له لا تتغير.
- اختبار المسار `apps/server/test/routes/crests_routes_test.dart` (ثلاثة جديدة بمنفذ وهمي للربط عبر `forTesting`): الفريق المرفوع يظهر في `teams` ويغيّر الـETag (ما كان 304 يصير 200)، و`teams` تتبع مفتاح شعارات الأندية، وفشل قراءة الربط يفشل البيان (503).
- لم تُمسّ نقطة الرفع بعد: 399b تقرأ `root.uploadTeamCrest` (وترجع `503` إن كان `null` كما في `getCrestManifest`). لم يُشغّل Dart في بيئة الإعداد.

## ما سلّمه 399b (`POST /owner/crests/teams/{teamId}`)

- `apps/server/routes/owner/crests/teams/[teamId]/index.dart` (جديد): الجسم بايتات PNG خام (لا JSON ولا base64) تُقرأ حتى 262144 بايتاً لا أكثر (`readBoundedBytes`)، ثم `root.uploadTeamCrest`. الجواب `{"path": "teams/<id>.<8 hex>.png"}`؛ والتطبيق يجد عنوان الملف في `GET /crests` (`teams`) عند بدئه التالي.
- الرفض: المسار تحت `/owner` فتغطيه `ownerGate` بـ`404` لغير المالك (وتُسجَّل تغييرات المالك في سجله كغيرها)، والحالة نفسها ترفض ثانية (`409 admin.owner_only` لمشرف بلا مقعد، و`401` للاعب) فلا تقوم القاعدة على البوابة وحدها؛ غير PNG أو الفارغ `400 crest.not_png`؛ وفوق 256 ك.ب `400 crest.too_large` (تتوقف القراءة عند الحد)؛ ومعرّف غير UUID `400`؛ وفريق غير موجود `409 crest.team_not_found`؛ و`405` لغير POST؛ و`503 crests.unavailable` إن لم تُركَّب الحالة.
- لا `Content-Type` مطلوب: الخادم يتحقق من التوقيع بنفسه ولا يثق بما تدّعيه الواجهة، والسلة PNG وحدها.
- الاختبار `apps/server/test/routes/owner_team_crest_test.dart` (جديد) عبر المسار الحقيقي و`UploadTeamCrest` الحقيقي بأجهزة وهمية: رفع ناجح ثم `GET /crests` يُرجع الفريق في `teams`، ورفع ثانٍ يستبدله (مسار جديد و`version` جديد)، ورفض المشرف بلا مقعد واللاعب، وغير PNG والفارغ، وما فوق الحد (وما يساويه 262144 يُقبل)، ومعرّف غير صالح وفريق غير موجود، و405 و503. أما `404` البوابة فيثبته `owner_gate_test.dart` للشجرة كلها.
- لم يُمسّ `api_client` ولا التطبيق: 400 يضيف `uploadTeamCrest(teamId, bytes)`. لم يُشغَّل Dart في بيئة الإعداد.

## ما سلّمه 400 (`uploadTeamCrest` في `api_client`)

- `packages/api_client/lib/src/admin_api.dart`: دالة `uploadTeamCrest(teamId, bytes)` بعد `setClubCrestsEnabled`، تُرسل `POST /owner/crests/teams/{teamId}` ببايتات PNG خام بنوع `image/png` عبر `postBytes` (سابقة `replySupportImage`)، وتُرجع `Result<String>` هو مسار الملف المخزّن `path`. معرّف الفريق يُشفَّر بـ`Uri.encodeComponent`. لا قرار من العميل: الخادم يعيد التحقق من التوقيع والحجم والمالك.
- الاختبار `packages/api_client/test/owner_team_crest_api_test.dart` (جديد) بـ`MockClient`: المسار والطريقة والبايتات الخام ونوع المحتوى ورمز الدخول، ورفض الخادم (`crest.not_png`) يعود برمزه ورسالته، وفريق غير موجود (`crest.team_not_found`) لا يُعاد إرساله.
- لم يُمسّ التطبيق: 401a يقرأ `teams`، و401b شاشة المالك. لم يُشغَّل Dart في بيئة الإعداد.

## ما سلّمه 401a (قراءة `teams` في التطبيق)

- `apps/mobile/lib/core/crests/club_crests.dart`: `_wanted` يدخل `teams` بمفتاح `team:<id>` (بلا تصادم مع أي slug لأن الـslug لا يحمل نقطتين)، فينزّل ملفاتها ويحفظها ويُسقطها كشعارات الأندية (الملف `<id>.<8 hex>.png` يطابق نمط الاسم القائم)، وتتبع مفتاح شعارات الأندية كما في الخادم. `imageOf(slug, {teamId})` يعطي شعار المعرّف أولاً ثم شعار الاسم، و`ClubCrestScope.imageOf(context, slug, {teamId})` كذلك (وسيط اختياري فلا ينكسر مستدعٍ قائم).
- `apps/mobile/lib/features/competition/team_identity.dart`: `ResolvedTeamIdentity` يضيف `crestTeamId` (معرّف الفريق إن أعطاه المباراة، ويبقى `null` للفارغ)، وهو يُملأ في فرعي الحلّين (معثور في الكتالوج أو لا) فلا يتوقف على تحميله. `crestSlug` لم يتغيّر (الاختبارات القائمة عليه).
- اختبارات: `club_crests_test.dart` (أربعة جديدة: شعار الفريق بمعرّفه يغلب شعار النادي، ورفع جديد يستبدل الملف فوراً، وإطفاء شعارات الأندية يذهب بشعارات الفرق، والصورة المشارَكة لا ترسمها) و`team_identity_test.dart` (اثنان: المعرّف يمرّ معثوراً أو غير معثور، ولا معرّف للخالي أو الفارغ).
- لم يُوصَل الرسم بعد: `TeamLogo` (`apps/mobile/lib/core/ui/team_logo.dart`) ومواضع النداء (نحو عشرة، تمرّر `crestSlug:`) لا تعرف `crestTeamId`، فلا يظهر شعار الفريق المرفوع قبل سكربت 401a2 (خطة 401a حدّدت ملفين فقط، والتوصيل طبقة أخرى في ملفات كثيرة). لم يُشغَّل Dart في بيئة الإعداد.

## ما سلّمه 401a2 (رسم شعار الفريق المرفوع)

- `apps/mobile/lib/core/ui/team_logo.dart`: `TeamLogo` يأخذ `crestTeamId` اختيارياً ويمرّره إلى `ClubCrestScope.imageOf(context, crestSlug, teamId:)`، فشعار المعرّف المرفوع يغلب شعار النادي بالاسم، ولا شعار فتبقى الدائرة. مفتاح الصورة `teamLogo.crest.<slug>` كما كان، وللفريق بلا slug `teamLogo.crest.team:<id>`؛ فلا ينكسر اختبار قائم على المفتاح.
- مواضع النداء الثمانية (في سبعة ملفات) تمرّر `crestTeamId` من الهوية المحلولة: `fotmob_match_card.dart` (`_TeamColumn` بوسيط جديد مطلوب، و`_StartedSide` بعد بدء المباراة)، و`home_screen.dart`، و`match_details_page.dart`، و`day_hero_card.dart`، و`double_hits_card.dart`، و`prediction_history_screen.dart`، و`h2h_share_cards.dart`. في السجل يبقى المعرّف فارغاً لأن الشاشة تحلّ بالاسم وحده (`catalog: null`)، فلا شعار مرفوعاً هناك حتى يحمل صفّ السجل معرّف الفريق. وصورة المشاركة لا ترسم شعاراً (`hideForSharing`) فيبقى ذلك على حاله.
- اختبارات جديدة: `team_logo_uploaded_crest_test.dart` (الشعار بمعرّفه، والدائرة لمن لا ملف له، وشعار المعرّف يغلب شعار النادي، وشعار النادي إن لم يُرفع شيء، والدائرة أثناء التقاط المشاركة)، و`fotmob_match_card_team_crest_test.dart` (شاشة المباريات الحقيقية بخادم وهمي: فريق بشعار مرفوع يظهر بشعاره والآخر بدائرته)، و`team_logo_wiring_test.dart` (مسح للمصدر: كل نداء `TeamLogo` يعطي `crestSlug` يعطي `crestTeamId`). مساعد اختبار جديد `crestsHoldingTeams` في `test/support/team_marks.dart`.
- لا تبعية جديدة ولا هجرة ولا تغيير في الخادم. لم يُشغَّل Dart في بيئة الإعداد.

## ما سلّمه 401b1 (محوّل الصورة إلى PNG)

- `apps/mobile/lib/core/crests/team_crest_png.dart` (جديد): `teamCrestPng(source, {maxBytes})` يحوّل بايتات الصورة التي يختارها المالك (JPEG أو PNG أو WEBP) إلى PNG لا يتجاوز `maxBytes` (الافتراضي `ClubCrests.maxBytes` = 262144، فلا نسخة ثانية من الحد)، بـ`dart:ui` وحده (القرار الهندسي 3: لا تبعية). يقرأ الأبعاد بـ`ImageDescriptor` ثم يجرّب أطول ضلع بالترتيب `teamCrestSides` (512 فـ384 فـ256 فـ192 فـ128 فـ96) ويقف عند أول ملف يسعه الحد؛ لا يكبّر صورة صغيرة، ويحفظ النسبة والشفافية، ويأخذ الإطار الأول من الصور المتحركة.
- يُرجع `null` لما ليس صورة يقرؤها الجهاز ولما لا يسعه الحد في أي حجم (لا يرمي)، ويسجّل السبب بـ`debugPrint` كما يفعل `sharePicture`. واجهة 401b2 تقول للمالك «تعذّر قراءة الصورة» عند `null`.
- الخادم لا يثق به: `UploadTeamCrest` يعيد التحقق من التوقيع والحجم (399b)؛ المحوّل يوفّر على المالك رفضاً بعد الرفع لا أكثر.
- الاختبار `apps/mobile/test/core/crests/team_crest_png_test.dart` (جديد): صورة كبيرة 2000x1000 تصير 512x256، وصغيرة 64x48 تبقى بحجمها وزاويتها شفافة ووسطها معتم، وصورة ضجيج 1024x1024 تُصغَّر حتى تسع الحد (ومع حد أضيق بايتاً واحداً يُؤخذ الحجم الأصغر التالي)، و`null` حين لا حجم يسع الحد، و`null` لنص ولملف فارغ. الصور يرسمها `dart:ui` نفسه فلا ملف اختبار، وكل اختبار داخل `tester.runAsync` على سابقة `share_picture_test.dart`.
- لا يستدعيه أي كود بعد (401b2). لا تبعية جديدة ولا خادم ولا هجرة. لم يُشغَّل Dart في بيئة الإعداد (يُشغَّل على الجهاز).
- ما لم يُتحقَّق منه: لا سابقة في الشجرة لفك صورة بـ`dart:ui` (`ImmutableBuffer` و`ImageDescriptor.encoded` و`instantiateCodec`) فأول ترجمة على الجهاز هي الفحص؛ ودوران EXIF لصور الكاميرا لم يُفحص (شعارات المعرض غالباً لقطات PNG).

## قرارات هندسية لـ401b2 (2026-12-03، بتفويض المالك)

1. **التجزئة:** 401b2 تنقسم إلى 401b2a (القائمة) و401b2b (الرفع) بقاعدة حجم السكربت (طبقة واحدة، نحو 150 سطراً متغيراً)، وكل واحد مُجتاز بمفرده.
2. **المكان:** قسم داخل تبويب «الشعارات» بملف جديد `team_crests_panel.dart` يستدعيه `ClubCrestsSection`، لا تبويب جديد: أرقام `admin.owner.tab.N` تعتمد عليها ثلاثة اختبارات (`owner_h2h_section_test` و`owner_switches_section_test` و`owner_audit_section_test`).
3. **تحديد «بلا شعار»:** كتالوج الفرق (`teamCatalogProvider`) بترتيب العرض نفسه (`resolveTeamIdentity` ثم `ClubCrests.imageOf(slug, teamId:)` ثم العلم)، لا مسار خادم جديد، فالقائمة تطابق ما يراه اللاعب.
4. **شعارات الأندية مطفأة:** `ClubCrests._wanted` يتجاهل شعارات الفرق المرفوعة إن كان `clubsEnabled` مطفأً، فلا تظهر القائمة وتُعطّل الملاحظة الرفع بدلها (لئلا ينجح رفع لا يظهر). كذلك هاتف لا يحمل أي شعار بعد: لا قائمة (كل الفرق كانت ستبدو عارية).
5. **منتقي الصور (401b2b):** مزوّد قابل للاستبدال على شكل `supportImagePickerProvider`، بلا `imageQuality` ولا `maxWidth` (الضغط قد يحوّل PNG إلى JPEG ويفقد الشفافية، والتصغير يتولاه `teamCrestPng`).
6. **بعد الرفع (401b2b):** `clubCrestsProvider.refresh()` ثم `ref.invalidate(adminCrestsProvider)`، وإن بقي الفريق بلا صورة يُعاد الاستدعاء مرة (`refresh()` يشارك تحديثاً جارياً بدأ قبل الرفع).
7. **السجل (401b2b):** تسمية «رُفع شعار فريق» لـ`uploaded` فقط. الخادم لا يُرجع `team_id` في أحداث السجل (`postgres_crest_catalog.dart`) و`CrestEventDto` لا يحمله، فاسم الفريق في السجل إصلاح لاحق مستقل (الخادم أولاً، حقل اختياري).
8. **المحوّل (401b2b):** `teamCrestPng` الحقيقي بلا حقن، فالاختبار يمرّ بالمسار الفعلي داخل `tester.runAsync`، وللفشل يكفي تمرير نص.
9. **خارج النطاق:** استبدال شعار خاطئ لفريق له شعار (القائمة تعرض الفرق بلا شعار فقط كما في الخطة)، إن أراده المالك فبسكربت مستقل.

## ما سلّمه 401b2a (قائمة الفرق بلا شعار)

- `apps/mobile/lib/features/admin/screens/sections/team_crests_panel.dart` (جديد): `teamsWithoutCrest(catalog, crestOf)` دالة نقية تُرجع الفرق التي لا ترسم علماً (`resolveTeamIdentity(...).assetPath`) ولا شعاراً (`crestOf(slug, teamId)`)، و`TeamCrestsPanel(clubsEnabled:)` بطاقة «فرق بلا شعار»: عددها من الكتالوج، بحث بالاسم، صفحة من `teamCrestsPageSize` (30) فريقاً مع سطر «يظهر N من M»، وتستمع لـ`ClubCrestScope` فتُحدَّث نفسها عند وصول شعار. تصمت بملاحظة (مفتاحها `admin.teamCrests.off` و`admin.teamCrests.notReady`) ولا تطلب `/teams` إن أُطفئت الشعارات أو لم يحمل الهاتف شعاراً أو لا نطاق شعاراتٍ حول القسم.
- `club_crests_section.dart`: نداء واحد `TeamCrestsPanel(key: Key('admin.teamCrests'), clubsEnabled: data.clubsEnabled)` بعد بطاقة المفتاح قبل حقل البحث عن الشعارات. لا تغيير في `OwnerGeneralSection` فأرقام التبويبات كما هي.
- اختبار `apps/mobile/test/features/admin/team_crests_panel_test.dart` (جديد) عبر `ClubCrestsSection` الحقيقية و`TeamsApi` وخادم وهمي: فريق بشعار نادٍ بالاسم أو علم أو شعار مرفوع لا يظهر، والبقية تظهر؛ البحث؛ صفحة من 40 فريقاً؛ لكل فريق شعار؛ الشعارات مطفأة؛ هاتف بلا شعار؛ بلا `ClubCrestScope`؛ فشل قراءة الكتالوج ثم الإعادة؛ 360px بخط ×2.
- لا تبعية جديدة ولا خادم ولا هجرة ولا مساس بتبويبات المالك. لم يُشغّل Dart في بيئة الإعداد (يُشغّل على الجهاز).
- ما لم يُتحقّق منه: استجابة `500` من `/teams` تصل إلى حالة الخطأ دون إعادة محاولة من النقل (اختبار «فشل قراءة الكتالوج»)؛ والمتابعة الفعلية على الهاتف: القائمة تظهر بعد أن يُحمّل التطبيق شعاراته (الملاحظة «لا شعارات محمّلة» تظهر قبله).
- لا رفع بعد: القائمة تعرض ولا تفعل شيئاً (401b2b).

## ما سلّمه 401b2b (واجهة رفع شعار الفريق)

- `team_crests_panel.dart`: `teamCrestPickerProvider` (يفتح المعرض بلا `imageQuality` ولا `maxWidth`، ويُستبدل في الاختبارات)، وزر «اختر صورة» لكل صف (`admin.teamCrests.pick.<id>`، ودلالته «اختر صورة: اسم الفريق») تحته `teamCrestPng` ثم معاينة فيها «رفع» و«إلغاء» (`admin.teamCrests.preview` و`.upload` و`.cancel`) ثم `uploadTeamCrest` ثم `refresh()` لشعارات الهاتف (ومرة ثانية إن بقي الفريق عارياً لأن التحديث الجاري يُشارَك) ثم `onUploaded`. فريق واحد في كل مرة وبقية الأزرار معطّلة. الرسائل: «تعذّر فتح الصور. حاول مرة أخرى.»، و«تعذّر تحويل الصورة إلى شعار...» (`admin.teamCrests.refused`)، و«رُفع شعار «الاسم»»، ورسالة الخادم عند الرفض مع بقاء الفريق في القائمة.
- `club_crests_section.dart`: `onUploaded: () => ref.invalidate(adminCrestsProvider)` فيُقرأ السجل من جديد، وتسمية `uploaded` في `_actionLabel` («رُفع شعار فريق»).
- `team_crests_panel_test.dart`: سبعة اختبارات جديدة فوق عشرة: رفع ناجح (معاينة ثم رفع PNG حقيقي بتوقيعه وحجمه تحت الحد، ثم خروج الفريق من القائمة وظهور حدث `uploaded` في السجل)، إلغاء المعاينة، معرض مغلق، ملف ليس صورة، معرض لا يُفتح، رفع مرفوض من الخادم، ودلالة الزر. الخادم الوهمي يحمل الشعارات المرفوعة في قائمته فيقرؤها الهاتف عند التحديث. الاختبارات تنتظر `teamCrestPng` الحقيقي بـ`runAsync`.
- لا تبعية جديدة (`image_picker` قائمة) ولا خادم ولا هجرة. لم يُشغَّل Dart في بيئة الإعداد (يُشغَّل على الجهاز).
- ما لم يُتحقَّق منه: مرور الاختبارات الجديدة على الجهاز (انتظار المحوّل بالساعة الحقيقية وفتح الحوار)، والتجربة الفعلية على الهاتف بعد الدفع: رفع شعار لفريق بلا شعار ثم فتح مباراته.
- حدث `uploaded` يظهر في السجل بلا اسم الفريق (قرار 7: إصلاح مستقل، الخادم أولاً).

## ما سلّمه 401d و401e (بعد أول تجربة على الهاتف، 2026-12-03)

- أول تشغيل فعلي لـ`teamCrestPng` (نسخة ويب على `localhost:8081`، صورة PNG مربعة 1024) رفض الصورة قبل أي رفع. السبب كان في `debugPrint` فقط، فسلّم **401d** `onFailure` اختيارياً في `teamCrestPng` تعرضه اللوحة في سطر ثانٍ مع حجم الملف المختار (126090 بايت في التجربة).
- ظهر السبب: `Unsupported operation: ImageDescriptor.width is not supported on web`. فاستُبدل في **401e** قراءة الأبعاد: `_sizeOf` يفكّ الإطار الأول بـ`ui.instantiateImageCodec` ويقرأ `image.width` و`image.height`، و`_fit` يصغّر بالنداء نفسه (`targetWidth` و`targetHeight` و`allowUpscaling: false`)؛ لا `ImmutableBuffer` ولا `ImageDescriptor` بعد الآن. وحارس مصدر في `team_crest_png_test.dart` يمنع عودة `ImageDescriptor` إلى الملف.
- هذا يصحّح ما كتبه 401b1 أعلاه عن `ImageDescriptor` (النداءات «لا سابقة لها»، فأول ترجمة هي الفحص: وقد فحصت فعلاً وفشلت على الويب).
- لم يُتحقَّق منه: أن `instantiateImageCodec` بأبعاد هدف يعمل على الويب كما يعمل في الاختبارات؛ التجربة التالية على الجهاز هي الفحص، ومعها تظهر رسالة السبب إن بقي عائق آخر.

## ما سلّمه 401c (التوثيق الختامي)

- `docs/project-context.md`: قسم جديد «Team crests uploaded from the owner's panel (scripts 395-401c)» بعد قسم 394، علامة `NK401c_01`؛ وهذه الخطة: الجدول وسطر القسم 9 وترويسة الحالة؛ وسطر session-log. توثيق فقط: لا كود ولا هجرة ولا خادم.
- انتهت سكربتات الخطة. المتبقي بيد المالك بهذا الترتيب: تطبيق `0230` في SQL Editor، ثم `git push origin main` بإذنه (الخادم قبل التطبيق)، ثم تثبيت التحديث وتجربة الهاتف.
- خارج الخطة، وقد يأتي بسكربتات مستقلة إن طلبها المالك: اسم الفريق في سجل الأحداث (يحتاج حقل `team_id` من الخادم أولاً)، واستبدال شعار خاطئ لفريق له شعار، ومسح الملف القديم بعد الاستبدال.

## جدول المتابعة

الترقيم يتبع آخر علامة في `docs/checkpoints/session-log.md`.

| # | السكربت | الملفات | الحالة |
|---|---|---|---|
| 395 | هجرة `0230`: `media.team_crest_links` + `uploaded` في `crest_events` + اختبار SQL + حفظ الخطة | `supabase/migrations/0230_*`، `supabase/tests/0230_*`، هذه الخطة، session-log | تم (NK395) |
| 396 | عقد: حقل `teams` (معرّف الفريق إلى slug) اختياري في `CrestManifestDto` وافتراضه `{}` + اختبار | `packages/contracts/lib/src/crest_dto.dart`، `packages/contracts/test/crest_dto_test.dart` | تم (NK396) |
| 397a | تطبيق: منفذا `TeamCrestLinks` و`CrestFileUploader` (واجهات فقط) + دالة مسار الملف واللاحقة + اختبار الدالة | `packages/application/lib/src/media/ports/*`، اختبارها | تم (NK397a) |
| 397b | تطبيق: حالة استعمال `UploadTeamCrest` (بوابة المالك، التحقق من معرّف الفريق وتوقيع PNG والحجم، `Result/AppError`) + اختباراتها بأجهزة وهمية | `packages/application/lib/src/media/*`، اختبارها | تم (NK397b) |
| 397c | تطبيق: `GetCrestManifest` يُرجع `teams` ويدخلها في `version` + اختبار | `packages/application/lib/src/media/club_crests.dart`، اختبارها | تم (NK397c) |
| 398a | بنية تحتية: تنفيذ `TeamCrestLinks` على Postgres (كتابة الربط وصف الشعار وحدث `uploaded` في عبارة واحدة) + اختبار | `packages/infrastructure/lib/src/media/*`، اختبارها | تم (NK398a) |
| 398b | بنية تحتية: تنفيذ `CrestFileUploader` فوق `SupabaseCrestFiles` (`put` بنوع `image/png`) + اختبار | `packages/infrastructure/lib/src/media/supabase_crest_files.dart`، اختبارها | تم (NK398b) |
| 399a | الخادم: التركيب في `composition_root.dart` + `GET /crests` يكتب `teams` في الـDTO + اختبار المسار | `apps/server/lib/composition/composition_root.dart`، `apps/server/routes/crests/index.dart`، اختباراتهما | تم (NK399a) |
| 399b | الخادم: `POST /owner/crests/teams/{teamId}` (بايتات خام، `404` لغير المالك، `405` لغير POST، `400` لنوع/حجم/معرّف خاطئ) + اختبارات عبر المسار الحقيقي | `apps/server/routes/owner/crests/teams/[teamId]/index.dart`، اختبارها | تم (NK399b) |
| 400 | `api_client`: دالة `uploadTeamCrest(teamId, bytes)` عبر `postBytes` + اختبار | `packages/api_client/lib/src/admin_api.dart`، `packages/api_client/test/*` | تم (NK400) |
| 401a | التطبيق (قراءة): `ClubCrests` يحمل `teams`، و`resolveTeamIdentity` يفضّل الربط بالمعرّف ثم الاسم + اختبار | `apps/mobile/lib/core/crests/club_crests.dart`، `apps/mobile/lib/features/competition/team_identity.dart`، اختباراتهما | تم (NK401a) |
| 401a2 | التطبيق (الرسم): `TeamLogo` يأخذ `crestTeamId` اختيارياً ويمرّره إلى `ClubCrestScope.imageOf(..., teamId:)`، ومواضع النداء تمرّر `identity.crestTeamId` + اختبار ظهور شعار الفريق في البطاقة | `apps/mobile/lib/core/ui/team_logo.dart` ومواضع النداء (البحث عن `crestSlug:`)، اختباراتها | تم (NK401a2) |
| 401b1 | التطبيق (المحوّل): `teamCrestPng` يحوّل الصورة المختارة إلى PNG ≤256 ك.ب بـ`dart:ui` (تصغير بلا تكبير ولا تشويه، الشفافية باقية) + اختباره | `apps/mobile/lib/core/crests/team_crest_png.dart`، اختباره | تم (NK401b1) |
| 401b2a | التطبيق (واجهة المالك، القائمة): قسم «فرق بلا شعار» داخل تبويب الشعارات: كتالوج الفرق ناقصاً ما يرسم شعار نادٍ أو مرفوعاً أو علماً، بحث، وصمت حين تُطفأ شعارات الأندية أو لا يحمل الهاتف شعاراً + اختباره | `apps/mobile/lib/features/admin/screens/sections/team_crests_panel.dart`، `club_crests_section.dart`، اختباره | تم (NK401b2a) |
| 401b2b | التطبيق (واجهة المالك، الرفع): زر «اختر صورة» لكل فريق في القائمة، منتقٍ قابل للاستبدال، `teamCrestPng`، معاينة، `uploadTeamCrest`، تحديث الشعارات وظهور الشعار، وتسمية `uploaded` في السجل + اختباره | `team_crests_panel.dart`، `club_crests_section.dart`، اختباره | تم (NK401b2b) |
| 401c | التوثيق الختامي: project-context + تعليم الجدول | `docs/project-context.md`، session-log، هذه الخطة | تم (NK401c) |
| 401d | التطبيق (تشخيص): رسالة رفض التحويل تذكر حجم الملف المختار وسبب الفشل (`onFailure` في `teamCrestPng`) + اختبارات | `team_crest_png.dart`، `team_crests_panel.dart`، اختبار المحوّل | تم (NK401d) |
| 401e | التطبيق (إصلاح): المحوّل يقرأ الأبعاد من إطار مفكوك لا من `ImageDescriptor` (غير مدعوم على الويب) + حارس مصدر | `team_crest_png.dart`، اختباره | تم (NK401e) |

الترتيب بالتسلسل أعلاه. الهجرة قبل الخادم، والخادم قبل التطبيق، والتوثيق آخراً.

## الاختبارات (عبر نقاط الدخول الحقيقية، ويُشغَّل معها `test/audit/`)

1. رفض الرفع من غير المالك (المسار الحقيقي `POST /owner/crests/teams/{teamId}`).
2. رفض غير PNG وما فوق 262144 بايت ومعرّف فريق غير صالح.
3. رفع ناجح: صف الربط والملف والحدث `uploaded`، ثم `GET /crests` يُرجع الفريق في `teams`.
4. رفع ثانٍ لنفس الفريق يستبدل الشعار (مسار جديد، فلا يبقى الكاش القديم).
5. الشاشة الحقيقية: فريق بلا شعار يظهر في لوحة المالك، وبعد الرفع يظهر بشعاره في بطاقة المباراة.

## ملاحظات التسليم

- لا يُشغَّل Dart في بيئة الإعداد، فتُجرَّب السكربتات على جهاز المالك: `dart format` ثم `dart analyze --fatal-warnings` ثم `import_lint` ثم الاختبارات المتأثرة. وكذلك SQL (لا PostgreSQL في بيئة الإعداد): الاختبار على CI عند الدفع.
- **تطبيق `0230` في SQL Editor قبل أي دفع**، ثم الخادم، ثم التطبيق. لا دفع دون إذن المالك الصريح (`git push origin main`).
- التجربة النهائية على الهاتف: رفع شعار لفريق بلا شعار ثم فتح المباراة للتأكد من ظهوره.

---

### سطر القسم 9 («الحالة الحالية»)

- **إصلاح جديد (395 إلى 401)** انتهى تنفيذه (بانتظار تطبيق `0230` والدفع وتجربة الهاتف) بطلب المالك 2026-12-02: رفع شعار الفريق من لوحة المالك بربط معرّف الفريق بشعاره على الخادم (الخيار 1؛ PNG حتى 256 ك.ب). آخر سكربت مُلتزَم: 401c (التوثيق الختامي، علامة `NK401c`)؛ قبله 401b2b (واجهة رفع شعار الفريق في `team_crests_panel.dart`، علامة `NK401b2b`)؛ قبله 401b2a (قائمة الفرق بلا شعار في تبويب الشعارات بملف `team_crests_panel.dart`، علامة `NK401b2a`)؛ قبله 401b1 (محوّل الصورة إلى PNG ≤256 ك.ب في `core/crests`، علامة `NK401b1`)؛ قبله 401a2 (`TeamLogo` يرسم شعار الفريق المرفوع بمعرّفه ومواضع النداء تمرّره، علامة `NK401a2`)؛ قبله 401a (`ClubCrests` يحمل `teams` والهوية تحمل `crestTeamId`، علامة `NK401a`)؛ قبله 400 (`uploadTeamCrest(teamId, bytes)` في `api_client`، علامة `NK400`)؛ قبله 399b (نقطة الرفع `POST /owner/crests/teams/{teamId}`، علامة `NK399b`)؛ قبله 399a (تركيب المنفّذ في `composition_root.dart` و`teams` في `GET /crests`، علامة `NK399a`)؛ قبله 398b (تنفيذ `CrestFileUploader` فوق `SupabaseCrestFiles`، علامة `NK398b`)؛ قبله 398a (تنفيذ `TeamCrestLinks` على Postgres، علامة `NK398a`)؛ قبله 397c (`GetCrestManifest` يُرجع `teams` ويدخلها في `version`، علامة `NK397c`)؛ قبله 397b (حالة الاستعمال `UploadTeamCrest`، علامة `NK397b`)؛ قبله 397a (منفذا `TeamCrestLinks` و`CrestFileUploader` ودالة `TeamCrestPath`، علامة `NK397a`)؛ قبله 396 (حقل `teams` الاختياري في `CrestManifestDto`، علامة `NK396`؛ قبله 395: هجرة `0230`، علامة `NK395`). الخطوة التالية الدقيقة: لا سكربت بعد (انتهت سكربتات 395 إلى 401c): تطبيق هجرة `0230` في SQL Editor، ثم الدفع بإذن المالك (الخادم قبل التطبيق)، ثم تجربة الهاتف؛ ويُطبَّق `0230` في SQL Editor قبل أي دفع.
