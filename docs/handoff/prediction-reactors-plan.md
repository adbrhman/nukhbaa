# خطة: من تفاعل على توقعي (rxr01 وrxr02)

> **ملف قائم بذاته.** لا يحلّ محل شيء ولا يمسّ `docs/handoff/ten-groups-elite-cup-plan.md` (فيه خطة الإعلان الجارية). كل بند مقسوم إلى a وb وc (القرار d11) ليكمل أي حساب من حيث توقف السابق.

البروتوكول: `docs/agent-script-protocol.md`. القالب: `docs/handoff/fix-section-template.md`.

> **آخر تحديث لهذا الملف: 2026-12-08.** نُفّذ rxr01a (وضع هذه الخطة). نُفّذ rxr01b (الخادم) بالموصى به في d1 وd2. نُفّذ rxr01c (التطبيق). التالي: rxr02a (تثبيت تقسيم الإشعار) ثم rxr02b (الخادم) ثم rxr02c (التطبيق). <!-- NKrxr01c:1 -->

## ما سُئل عنه

طلب المالك (2026-12-08): «أريد أن أعرف من تفاعل على توقعي». اليوم يرى صاحب التوقع في ورقة توقعه عدد كل نوع تفاعل فقط (مثلاً «نار 1»)، ويصله إشعار نصّه «لاعب تفاعل مع توقعك. اضغط لترى جدول التوقعات.» بلا اسم.

## ما تثبته الشجرة

1. **المتفاعل مخزَّن أصلاً.** الجدول `social.prediction_reactions` (الهجرة 0094): `season_id` و`fixture_id` و`target_participant_id` (صاحب التوقع) و`user_id` (المتفاعل) و`emoji` و`reacted_at`. تفاعل حيّ واحد لكل (مباراة، صاحب توقع، متفاعل) (القيد `prediction_reactions_one_per_player`)، ولا يتفاعل اللاعب على توقعه (`social.prediction_reaction_self`)، والفهرس `(season_id, fixture_id)`. فالاسم يُجلب دون هجرة.
2. **القراءة الحالية عدّ بلا أسماء.** `PostgresPredictionReactionRepository.talliesSql` تعيد عدد كل نوع لكل توقع وعلم `mine` فقط؛ منفذها `PredictionReactionRepository.tallies`، وحالة استعمالها `ListPredictionReactions`، ومسارها `GET /seasons/{id}/fixtures/{fixtureId}/reactions`، وتقرؤها لوحة التوقعات في قراءة واحدة (`GetPredictionsBoard` ثم `predictions_board_mapper.dart`).
3. **البوابة.** `ListFixturePredictions`: عضو في الموسم، والمباراة مرتبطة به ومرئية، وانطلقت بساعة الخادم. أي قراءة جديدة تمرّ بها أولاً.
4. **الأسماء.** `ParticipantReader.findDisplayNames(List<ParticipantId>)` يعيد `identity.users.display_name` بمعرّف المشارك، والمتفاعل مخزَّن بمعرّف المستخدم، فيُربط بمشاركه في الموسم عبر `competition.participants` (القيد `participants_season_user_uniq` على `(season_id, user_id)` يضمن صفاً واحداً). الموقوف أو المخفي خارج كل اللوحات (`OffBoardParticipants`، سكربت 261)، فيُترك خارج القائمة أيضاً.
5. **الحظر على الهاتف.** الاسم المحظور يُستبدل بـ`blockedPlayerLabel` بالاسم المكتوب (`apps/mobile/lib/features/moderation/blocked_players.dart`، الدالة `blockKeyOf`). فالخادم يعيد الاسم الحقيقي ويطبّق التطبيق الحظر، كما في لوحة التوقعات.
6. **الورقة.** `PredictionReactionSheet` (`apps/mobile/lib/features/fixture_prediction/widgets/prediction_reaction_sheet.dart`): عند `isMine` تعرض «تفاعل اللاعبين مع توقعك» وأزرار الأنواع الستة بعدّادها بلا أسماء. نصوصها مكتوبة في الملف نفسه لا في ARB، فلا `flutter gen-l10n` في بنود التطبيق هنا.
7. **الإشعار.** `ReactToPrediction` ينشئ `prediction_reaction` عند أول تفاعل من لاعب (`write.inserted`؛ تبديل النوع لا ينشئ ثانياً)، وموضوعه المباراة والمتفاعل (`NotificationSubject.predictionReaction`)، ومعرّف المتفاعل يصل التطبيق في `NotificationDto.actorUserId`. لكن نصّ الصف ثابت في `apps/mobile/lib/features/notifications/notifications_screen.dart` (`'prediction_reaction' => 'لاعب تفاعل مع توقعك. ...'`) فلا اسم فيه، بينما ورقة التفاعل تقول للمتفاعل «يصله إشعار باسمك». والإشعار لا يصلح لذكر النوع (يتبدّل بعد إنشائه)، ويصلح للاسم.
8. **لا تُمسّ عمداً:** تفاعلات الدوريات (`/groups/...`)، وكتابة التفاعل (`ReactToPrediction`) وإنشاء الإشعار، ولوحة المشرف.

## قرارات المالك

> d1 وd2 مقترحان؛ نُفِّذ rxr01b بالموصى به فيهما بعد أن طلب المالك المتابعة بالجزء التالي (2026-12-08)، فإن عدّلهما المالك قبل rxr01c عُدِّل الخادم بسكربت تابع. d3 اعتمده المالك (2026-12-08)، فيبدأ rxr02a متى شاء.

- **d1، من يرى الأسماء.** الموصى به: **صاحب التوقع وحده، لتوقعه وحده**؛ بقية اللاعبين يرون العدّ كما اليوم. المسار الجديد بلا معامل «صاحب التوقع»: `GET /seasons/{id}/fixtures/{fixtureId}/my-reactors`، فلا يمكن طلب قائمة توقع غيره. السبب: وعدت الورقة المتفاعل بأن الإشعار يصل باسمه، ولم تعده بأن يراه كل اللاعبين. البديلان: (ب) كل لاعب يرى من تفاعل على أي توقع (مسار بمعامل صاحب التوقع)؛ (ج) لا أسماء، ويبقى العدّ فقط.
- **d2، شكل القائمة.** الموصى به: في ورقة توقعي تحت الأزرار، صف لكل متفاعل (اسمه ورمز تفاعله ووقته بتوقيت الرياض)، الأحدث أولاً، وبحدّ 100 صف، ولا قسم عند عدم وجود تفاعل. الموقوف والمخفي لا يظهران، والمحظور على هاتفك يظهر بـ«لاعب محظور».
- **d3، الإشعار. اعتمده المالك (2026-12-08):** «أي لاعب يُتفاعل على توقعه يظهر له في الإشعار أن فلاناً تفاعل على توقعك». الصيغة: يذكر الاسم («{الاسم} تفاعل مع توقعك. اضغط لترى جدول التوقعات.») بحقل جديد اختياري `actor_name` في `NotificationDto` يحلّه الخادم عند قراءة الإشعارات؛ العميل القديم يهمل الحقل ويبقى على النص العام، والمحظور يُستبدل على الهاتف. البديل: (ب) لا تغيير في الإشعار، والأسماء في الورقة فقط.
- **d4، حدود ثابتة.** لا حذف صف ولا هجرة: الجدول والفهرس الحاليان يكفيان. لا نقاط من التفاعل (قرار 2026-10-06 في الهجرة 0094). لا شيء يُدفع إلا بإذن المالك.

### جدول المتابعة

| # | السكربت | الملفات | الحالة |
|---|---|---|---|
| rxr01a | هذه الخطة | هذا الملف، session-log | نُفّذ (NKrxr01a) |
| rxr01b | الخادم: الاستعلام `reactorsSql` والمنفذ `reactors` في المستودع؛ حالة الاستعمال `ListMyPredictionReactors` (بوابة `ListFixturePredictions` ثم مشارك المتصل، وتصفية الموقوف والمخفي، والأسماء بنداء واحد)؛ `PredictionReactorsDto` في `contracts`؛ المسار `my-reactors`؛ التوصيل في `composition_root.dart`؛ اختبارات المستودع والمسار وSQL | `packages/application/lib/src/social/`, `packages/infrastructure/lib/src/social/postgres_prediction_reaction_repository.dart`, `packages/contracts/lib/src/prediction_reaction_dto.dart`, `apps/server/routes/seasons/[id]/fixtures/[fixtureId]/my-reactors/index.dart`, `apps/server/lib/composition/composition_root.dart`، واختباراتها، `supabase/tests/` | نُفّذ (NKrxr01b) |
| rxr01c | التطبيق: `api_client` ومزوّد وقائمة المتفاعلين في ورقة `isMine` مع الحظر؛ اختبار على الشاشة الحقيقية بعرض 360 ونص x2؛ يُشغَّل `test/audit/`؛ ثم التوثيق الختامي (`docs/project-context.md` وإغلاق الجدول) | `packages/api_client/lib/src/prediction_api.dart`, `apps/mobile/lib/features/fixture_prediction/`، واختباراتها، `docs/project-context.md` | نُفّذ (NKrxr01c) |
| rxr02a | تثبيت تقسيم الإشعار (d3 معتمد) | هذا الملف | لم يبدأ |
| rxr02b | الخادم: `actor_name` في قراءة الإشعارات (الأسماء بدفعة واحدة لا بنداء لكل صف) و`NotificationDto` | `packages/contracts/lib/src/notification_dto.dart`, `apps/server/lib/http/notification_dto_mapper.dart`، وحالة استعمال القراءة، واختباراتها | لم يبدأ |
| rxr02c | التطبيق: نصّ صف `prediction_reaction` بالاسم مع الحظر؛ ثم التوثيق الختامي | `apps/mobile/lib/features/notifications/notifications_screen.dart`، واختباره، `docs/project-context.md` | لم يبدأ |

الترتيب: الخادم قبل التطبيق (الحقل الجديد اختياري فيُرسَل أولاً)، والتوثيق آخراً.

اختبارات مطلوبة عبر نقاط الدخول الحقيقية: (1) المسار بالتوصيل الحقيقي: عضو بعد صافرة البداية يرى متفاعلي توقعه فقط، وقبلها `409 prediction.fixture_not_started`، وغير العضو `401` (رفض الصلاحية يُرمَّز 401 في `error_envelope.dart`)، والموقوف والمخفي غائبان؛ (2) استعلام المستودع على الجدول الحقيقي في `supabase/tests/`؛ (3) ورقة `isMine` الحقيقية بـ`ProviderScope` override بعرض 360 ونص x2، مع إثبات أن آخر صف بُني قبل أي `findsNothing`؛ ويُشغَّل معها `test/audit/`.

### ما ثبّته rxr01b

كُتب في 2026-12-08. <!-- NKrxr01b:2 -->

- **المنفذ:** `PredictionReactionRepository.reactors(seasonId, fixture, target, limit)` يعيد `PredictionReactor` (معرّف المتفاعل مشاركاً في الموسم، والنوع، والوقت)، الأحدث أولاً. و`reactorsSql` تربط `social.prediction_reactions` بـ`competition.participants` على `(season_id, user_id)`؛ فمن ليس مشاركاً في الموسم لا يُعاد.
- **حالة الاستعمال `ListMyPredictionReactors`:** البوابة `ListFixturePredictions` أولاً (عضو، مباراة مرتبطة ومرئية، بعد الصافرة)، ثم مشارك المتصل وحده (لا مدخل «صاحب التوقع»)، ثم تُقرأ حتى 400 صف، ويُسقط الموقوف والمخفي (`OffBoardParticipants`)، ويُقصّ العدد إلى 100، والأسماء بنداء واحد (`findDisplayNames`). لاعب بلا اسم يُعاد باسم فارغ ويقرّر التطبيق ما يعرضه.
- **المسار:** `GET /seasons/{id}/fixtures/{fixtureId}/my-reactors` يعيد `PredictionReactorsDto` (`reactors`: `participant_id` و`display_name` و`kind` و`reacted_at` بتوقيت UTC بصيغة ISO). قبل الصافرة `409 prediction.fixture_not_started`، وغير العضو `401 prediction.not_a_participant` (لا 403: هكذا يُرمَّز `ErrorKind.authorization` في `error_envelope.dart`، وهذا يصحّح ما كتبته الخطة)، وغير GET `405`.
- **ما يحتاجه rxr01c:** `display_name` فارغ لمن بلا اسم، و`reacted_at` قد يغيب فيُعرض الصف بلا وقت.
- **الاختبارات:** المستودع (ربط المعاملات وقراءة الصفوف والصف التالف) في `postgres_prediction_reaction_repository_test.dart`؛ وحالة الاستعمال (الترتيب والتصفية والسقف والبوابة) في `list_my_prediction_reactors_test.dart`؛ والمسار بالتوصيل الحقيقي في `prediction_reactions_route_test.dart`؛ وSQL في `supabase/tests/0094_prediction_reactions_test.sql` ويُشغَّل في CI (`db-tests.yml`) لا على الجهاز.
- **لم يُتحقَّق:** لم يُشغَّل Dart في بيئة الكتابة (التحليل والاختبارات على الجهاز بالسكربت)؛ لم يُشغَّل SQL على Postgres؛ سقف 400 قراءة قبل التصفية اختيار مني لا قياس؛ لم يُقَس الاستعلام بـ`EXPLAIN` (الفهرس `(season_id, fixture_id)` يكفي ظاهراً لأن المتفاعلين على توقع واحد لا يزيدون على لاعبي الموسم).

### ما ثبّته rxr01c

كُتب في 2026-12-09. <!-- NKrxr01c:2 -->

- **api_client:** `PredictionApi.listMyPredictionReactors` تقرأ `my-reactors`، وفي `prediction_reactions_providers.dart` المزوّد `myPredictionReactorsProvider` (لا إعادة محاولة: فشل القراءة يعني ورقة بلا قائمة والعدّ باقٍ).
- **الورقة:** في ورقة توقعي (`isMine`) فقط، تحت أزرار الأنواع، قسم «من تفاعل مع توقعك»: صف لكل متفاعل (رمز نوعه واسمه وتحته وقته بتوقيت الرياض بـ`formatDayAndTime`؛ الوقت تحت الاسم لا بجانبه كي لا يطفح الصف عند نص كبير)، الأحدث أولاً كما يرسلها الخادم، داخل `ListView` يتمرّر. لا قسم أثناء التحميل ولا عند الفشل ولا حين لا أحد تفاعل. المحظور على الهاتف يظهر بـ`لاعب محظور`، ومن بلا اسم بـ`لاعب` (`fixturePredictionsUnnamed` القائم، فلا تغيير في ARB ولا `gen-l10n`). نوع غير معروف يُسقط صفه. ورقة توقع لاعب آخر لا تطلب القائمة أبداً.
- **الاختبار:** `prediction_reactors_sheet_test.dart` عبر اللوحة الحقيقية و`PredictionApi` وخادم وهمي: الترتيب والنوع والوقت، والحظر، ومن بلا اسم، وقائمة فارغة، وردّ مرفوض (409)، وورقة لاعب آخر، وقائمة من 30 صفاً بعرض 360 ونص x2 يُتمرَّر فيها إلى آخر صف قبل أي تحقق. ويُشغَّل معها `test/audit/` واختبارات التفاعلات القائمة.
- **تصحيح لـrxr01b:** `const` ناقصة في اختبار حالة الاستعمال (ملاحظة `prefer_const_constructors` من المحلل).
- **لم يُتحقَّق:** لم يُشغَّل Dart (التحليل والاختبارات على الجهاز بالسكربت)؛ لم تُجرَّب الورقة على الهاتف؛ بعد الدفع يجب دفع الخادم قبل التطبيق، وإلا طلب التطبيق مساراً غير موجود فلا تظهر القائمة (لا خطأ ظاهر).

### ملاحظات التسليم

- لا هجرة في هذه الخطة، فلا شيء يُطبَّق في SQL Editor.
- سكربتات الكود تشغّل `dart analyze --fatal-warnings` وimport_lint والاختبارات المتأثرة على الجهاز؛ لا Dart في بيئة المساعد.
- بعد آخر سكربت ينتهي هذا الإصلاح، ثم يدفع المالك ما التُزم محلياً بإذن صريح (`git push origin main`)، والخادم قبل التطبيق.
