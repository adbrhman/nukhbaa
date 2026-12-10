# خطة: غرف التحدّي (مواجهات داخل «أصدقائي»)

10 ديسمبر 2026 · الحالة: **القرارات معتمدة، fdl00 إلى fdl08 منفَّذة، التالي fdl09** · المصدر: تقرير المواجهات + `nukhbaa-latest.zip`

لم يُشغَّل Dart ولا SQL. نسخة `friends-duels-plan.md` السابقة غير موجودة في المستودع المرفوع، فهذا الملف يحلّ محلها.

## 1) السلوك المطلوب (قرارات المالك)

**الإنشاء**
- أي عضو في حارة ينشئ غرفة لأعضاء حارته، وله غرفة واحدة غير منتهية.
- العدد زوجي من **10 إلى 20**. لا غرف أقل من 10.
- صاحب الغرفة يلغيها قبل موافقة المالك. دوره بعدها مراسلة المالك عبر الدعم.

**الموافقة (المالك = مالك التطبيق)**
- عند اكتمال العدد يصل المالك إشعار باسم الغرفة.
- يراجع العدد وأن الأعضاء حقيقيون، ثم يوافق أو يرفض.
- لا تظهر المواجهات ولا تبدأ قبل الموافقة.

**اللعب**
- قرعة المقاعد عند الموافقة، وتبدأ من أول جولة لم يبدأ أول كيك أوف فيها.
- كل لاعب يواجه الآخرين مرة واحدة (9 إلى 19 جولة). الفوز 3، التعادل 1، الخسارة 0، بقواعد المواجهات العام وجولاته (`h2h_rounds`).
- الخصم يظهر مع بداية أول مباراة في الجولة، وتوقعه لكل مباراة يظهر حين تبدأ.
- من يغادر الحارة يبقى مقعده ويُحتسب غائباً.

**النهائي**
- الأول ضد الثاني في الجولة التالية، والفائز «بطل [اسم الغرفة]».
- عند التعادل: الأكثر نتائج صحيحة في الغرفة، ثم الأعلى في الترتيب الشهري.

**الظهور**
- المشاركون يرون المواجهات. أعضاء الحارة يرون ترتيب الغرفة.

**تحكم المالك**
- يرى جميع الغرف، ويعلّق أو يحذف أي غرفة.
- مفتاح `friend_duels` للتشغيل والإيقاف، يبدأ مطفأ.

**خارج النطاق**
- بلا تاريخ انتهاء، وبلا أثر على الدفتر أو الشارات أو ترتيب الشهر أو المواجهات الرسمية.
- إشعارات اللاعبين مؤجلة. إشعار المالك داخل النطاق.

## 2) افتراضات (تُعدَّل إن خالفت قصدك)

- حد «الغرفة الواحدة» على الإنشاء، لا على الانضمام.
- الحذف إخفاء مع إبقاء السجل، لا مسح من القاعدة.
- الغرفة المعلّقة لا تُحتسب جولات تعليقها، وتستأنف من الجولة التالية.
- «الترتيب الشهري» هو ترتيب شهر النهائي.

## 3) حالات الغرفة

تجمع → بانتظار الموافقة → جارية → نهائي → منتهية.
وجانبياً: ملغاة، مرفوضة، معلّقة، محذوفة.

## 4) الطبقات المتأثرة

- قاعدة البيانات: هجرة 0235، إضافة فقط.
- domain، contracts، application، infrastructure.
- server: `routes/groups/[id]/duels` و`routes/owner/friend-duels`.
- api_client ثم mobile (شاشات اللاعب وقسم المالك).

## 5) جدول الحالة

ملفا كود كحد أقصى لكل سكربت مع اختباره. سطور barrel و`session-log.md` وهذه الخطة لا تُحسب. الأسماء مقترحة.

| السكربت | الملفات | الحالة |
| --- | --- | --- |
| fdl00 | هذه الخطة | ✅ |
| fdl01 | `0235_friend_duels.sql` (غرف، أعضاء، سجل إجراءات) + اختبار SQL | ✅ |
| fdl02 | `friend_duel_policy.dart` (الأحجام 10–20، القرعة، الجدول) + اختبار | ✅ |
| fdl03 | `friend_duel.dart`, `friend_duel_id.dart` + اختبار | ✅ |
| fdl04 | `friend_duel_final.dart` (كسر التعادل) + اختبار | ✅ |
| fdl05 | `friend_duel_dto.dart` + اختبار | ✅ |
| fdl05b | `0236_friend_duel_turns.sql` (عمود `turns`: ترتيب الجولات السري) + اختبار SQL + سطر في اختبار 0235 | ✅ |
| fdl06 | `friend_duel_store.dart`, `create_friend_duel.dart` + اختبار | ✅ |
| fdl07 | `join_friend_duel.dart`, `leave_friend_duel.dart` + اختبار | ✅ |
| fdl08 | `cancel_friend_duel.dart`, `review_friend_duel.dart` + اختبار | ✅ |
| fdl09 | `moderate_friend_duel.dart`, `list_all_friend_duels.dart` + اختبار | ⬜ |
| fdl10 | `friend_duel_sheet_reader.dart`, `get_friend_duel.dart` + اختبار | ⬜ |
| fdl11 | `list_friend_duels.dart` + اختبار | ⬜ |
| fdl12 | `postgres_friend_duel_store.dart` + اختبار | ⬜ |
| fdl13 | `postgres_friend_duel_sheet_reader.dart` + اختبار | ⬜ |
| fdl14 | إشعار المالك: الملفان يُحدَّدان بعد قراءة مسار الإشعارات | ⬜ |
| fdl15 | مفتاح المالك: يُحدَّد بعد قراءة مسار المفاتيح (قد ينقسم) | ⬜ |
| fdl16 | `friend_duel_dto_mapper.dart` + اختبار | ⬜ |
| fdl17 | `composition_root.dart`, `groups/[id]/duels/index.dart` + اختبار | ⬜ |
| fdl18 | `[duelId]/index.dart`, `join.dart` + اختبار | ⬜ |
| fdl19 | `leave.dart`, `cancel.dart` + اختبار | ⬜ |
| fdl20 | مالك: القائمة، الموافقة والرفض + اختبار | ⬜ |
| fdl21 | مالك: التعليق، الحذف + اختبار | ⬜ |
| fdl22 | api_client: `friend_duels_api.dart` + اختبار | ⬜ |
| fdl23 | api_client: `owner_friend_duels_api.dart` + اختبار | ⬜ |
| fdl24 | `friend_duel_providers.dart`, `friend_duel_texts.dart` + اختبار | ⬜ |
| fdl25 | `friends_league_board.dart`, `friend_duels_list.dart` + اختبار | ⬜ |
| fdl26 | `create_friend_duel_screen.dart` + اختبار | ⬜ |
| fdl27 | `friend_duel_screen.dart` + اختبار | ⬜ |
| fdl28 | `owner_friend_duels_section.dart` وربطه + اختبار | ⬜ |
| fdl29 | الإغلاق: الخطة و`project-context.md` | ⬜ |

**ما كان مفتوحاً وحُسم (fdl05b):** `drawTurns` يسحب ترتيباً سرياً للجولات، فأضافت هجرة 0236 العمود `friend_duels.turns` (القسم 12).

## 6) الجلسات

1) fdl00–02 · 2) fdl03–05 · 3) fdl06–07 · 4) fdl08–09 · 5) fdl10–11 · 6) fdl12–13 · 7) fdl14–15 · 8) fdl16–18 · 9) fdl19–21 · 10) fdl22–23 · 11) fdl24–26 · 12) fdl27–29

## 7) قبل النشر

تطبيق 0235 على القاعدة الحيّة يدوياً، ثم الخادم، ثم التطبيق. لا دفع بلا إذن المالك.

## 8) ما ثبّته fdl01 (من قراءة الشجرة)

- الجداول في `gamification`: `friend_duels` و`friend_duel_members` و`friend_duel_actions`، للخادم وحده (RLS بلا منح).
- الحالات في عمود `status`: gathering وawaiting_approval وrunning وfinal وfinished وcancelled وrejected. التعليق والحذف علامتان زمنيتان (`suspended_at`، `deleted_at`) لا حالتان.
- المقعد `slot` فارغ حتى القرعة، ويُضبط مرة واحدة والغرفة بانتظار الموافقة. ترتيب الموافقة في fdl08: الغرفة ممتلئة، ثم القرعة، ثم `status='running'` مع `approved_by` و`approved_at` في تحديث واحد.
- بدء الجولة الأولى لا يُخزَّن: هي أول جولة مواجهات أول كيك أوف فيها بعد `approved_at` (قد لا تكون الجولة معتمدة وقت الموافقة، فلا معرّف جولة يُحفظ).
- السجل: created وjoined وleft وfilled وcancelled وapproved وrejected وsuspended وresumed وdeleted. بلا مفتاح أجنبي للغرفة كي يبقى بعد حذف الحارة (حذف الحارة يحذف غرفها ولاعبيها كبقية جداولها).
- غرفة واحدة غير منتهية لكل منشئ: تعدّ gathering وawaiting_approval وrunning وfinal ولا تعدّ المحذوفة. الانضمام بلا حد.
- لم تُحكَم في القاعدة عمداً: هوية المُوافِق (حارس المالك في الخادم)، وإخراج لاعب من غرفة (من يغادر الحارة يبقى مقعده).
- اختيارات مني تعدّلها قبل fdl02: (أ) اسم الغرفة من 1 إلى 80 حرفاً كاسم الحارة؛ (ب) المنشئ لاعب في غرفته، يكتب صف عضويته fdl06 لا القاعدة؛ (ج) «استئناف» الغرفة المعلّقة إجراء في السجل، ولم يُذكر في صف fdl21 (التعليق والحذف فقط).

## 9) ما ثبّته fdl03 (من قراءة الشجرة)

- `FriendDuelStatus` بقيم عمود `status` نفسها، و`final` اسمها في Dart `finalMatch` لأن `final` كلمة محجوزة. الانتقالات هي حواف المشغّل `check_friend_duel_update` في 0235، ومصفوفتها كاملة في الاختبار.
- `FriendDuel` هو الغرفة وحدها، دون لاعبيها: شرط الامتلاء للخروج من التجمّع وشرط القرعة الكاملة للتشغيل يبقيان على حالات الاستخدام (fdl07، fdl08) والقاعدة.
- يُحسب طول الاسم بالحروف كما يعدّها `char_length` (code points)، لا بوحدات UTF-16، فلا يُرفض في Dart اسم تقبله القاعدة.
- اختيارات مني تعدّلها قبل fdl08: (د) الغرفة المعلّقة لا تتغير حالتها حتى تُستأنف، فلا يلغيها صاحبها أثناء التعليق؛ (هـ) التعليق للغرف غير المنتهية فقط؛ (و) الحذف مسموح في أي حالة وهو نهائي: لا يتغير شيء في الغرفة بعده.

## 10) قرار النهائي (fdl04، قرار المالك 2026-12-10)

الأول في جدول الغرفة ضد الثاني، و`FriendDuelFinal.decide` يحسم بهذا الترتيب:

1. الحاضر يغلب الغائب. الحاضر من توقّع مباراة واحدة على الأقل من مباريات جولة النهائي.
2. نقاط النهائي.
3. الأكثر نتائج صحيحة في الغرفة كلها، أي جولاتها والنهائي، والدقيقة منها تُحسب صحيحة.
4. الأعلى في الترتيب الشهري لشهر النهائي، ومن له ترتيب يتقدّم على من لا ترتيب له.
5. الحسم الأخير: صاحب المركز الأول في جدول الغرفة.

إن غاب الاثنان معاً يبدأ الحسم من البند 3، فللغرفة بطل دائماً. هذا خلاف الكأس، حيث يخسر الطرفان إذا غابا. أرقام كل طرف (نقاط النهائي وتوقعاته، والنتائج الصحيحة، والترتيب الشهري) يقرؤها `friend_duel_sheet_reader` في fdl10، ولا يُحفظ قرار النهائي في 0235 بعد.

## 11) ما ثبّته fdl05 (من قراءة الشجرة)

`packages/contracts/lib/src/friend_duel_dto.dart`، ملف واحد يعيد استخدام `H2hStandingDto` و`H2hRoundViewDto` من `h2h_league_dto.dart` لأن الغرفة تلعب بقواعد المواجهات نفسها، بنمط `GroupDto` (`schemaVersion` و`fromJson` و`toJson` والمساواة):

1. `FriendDuelDto` (الغرفة في القوائم): `id` و`groupId` و`name` و`size` و`status` و`memberCount` و`creatorId` و`creatorName` و`createdAt` و`approvedAt?` و`suspended` و`isMember` و`championUserId?` و`championName?`.
2. `FriendDuelMemberDto`: `userId` و`displayName` و`avatarUrl?` و`isCreator`.
3. `FriendDuelFinalDto`: `firstUserId` و`firstName` و`secondUserId` و`secondName` و`winnerUserId?` و`outcome?`.
4. `FriendDuelSheetDto` (صفحة الغرفة): الغرفة و`members` و`standings` (`H2hStandingDto`، فارغة قبل الموافقة) و`rounds` (`H2hRoundViewDto` للمشارك فقط، والخصم مخفي حتى أول كيك أوف) و`finalMatch?`.
5. `CreateFriendDuelRequestDto`: `name` و`size`.
6. `OwnerFriendDuelDto` (قائمة المالك): الغرفة و`groupName` و`deletedAt?`.

- تصحيحان على المقترح: (أ) لا استيراد لـ`shared`: حزمة contracts بلا تبعيات في `pubspec.yaml` ولا ملف فيها يستورد `shared`، فالملف يستورد `h2h_league_dto.dart` وحده. (ب) `H2hStandingDto` و`H2hRoundViewDto` بلا `==`، فمساواة `FriendDuelSheetDto` تقارن قوائمهما بما تكتبه على السلك (`jsonEncode` لـ`toJson`).
- الحالة `status` برمز العمود نفسه (`FriendDuelStatus.wireValue`، و`final` للنهائي). `outcome` بأسماء `FriendDuelFinalOutcome`: `walkover` و`points` و`correct` و`monthly` و`table`. حقل النهائي في Dart اسمه `finalMatch` ومفتاحه على السلك `final`. التحويل من الدومين إلى هذه الرموز مهمة `friend_duel_dto_mapper.dart` (fdl16).
- تفويض المالك 2026-12-10 («أريد الأفضل للتطبيق في كل الأحوال»): تُعتمد اختيارات (د) و(هـ) و(و) كما كُتبت في القسم 9، وتُحسم هجرة 0236 (عمود `friend_duels.turns`) بالإضافة، في سكربت مستقل قبل fdl06 يُضاف صفه إلى الجدول عنده.

## 12) ما ثبّته fdl05b (من قراءة الشجرة)

- هجرة 0236 تضيف `friend_duels.turns` (`smallint[]`، فارغ حتى المراجعة)، وتستبدل حارس `check_friend_duel_update` من 0235 بنسخة تضيف ثلاثة حرّاس: التبديل صحيح (طوله `size - 1` ويضم 1 إلى `size - 1` مرة واحدة، بلا تكرار ولا فراغ)؛ ويُكتب مرة واحدة ولا يتغيّر ولا يُمسح؛ ولا يُكتب إلا والغرفة بانتظار الموافقة وتبقى كذلك أو تبدأ التشغيل. والغرفة لا تبدأ التشغيل بدونه، كما لا تبدأه بمقاعد غير مقروعة.
- تصير موافقة fdl08 بهذا الترتيب: الغرفة ممتلئة، ثم القرعة (`slot`)، ثم `turns` مع `status='running'` و`approved_by` و`approved_at` في تحديث واحد (أو `turns` قبله والغرفة بانتظار الموافقة). القيم من 1 إلى `size - 1` كما تسحبها `FriendDuelPolicy.drawTurns`.
- `turns` لا تدخل أي DTO: `friend_duel_store` (fdl06) يقرأها للجدولة فقط، ولا تخرج من الخادم.
- لزم تعديل اختبار 0235 بسطر (كتابة `turns` بعد القرعة) لأن الغرفة لم تعد تعمل بدونه، فيمس هذا السكربت ثلاثة ملفات كود (الهجرة واختبارها واختبار 0235).
- قبل النشر (القسم 7): تطبيق 0235 ثم 0236 يدوياً على القاعدة الحيّة، ثم الخادم.

## 13) ما ثبّته fdl06 (من قراءة الشجرة)

- `FriendDuelStore` (منفذ في application) بدالة واحدة للآن: `createWithCreator(FriendDuel)` تكتب الغرفة ومقعد منشئها وسجل `created` في معاملة واحدة. باقي دواله تُضاف في fdl07 إلى fdl11.
- `CreateFriendDuel` يتحقق من الدور ثم من المدخلات (الاسم والحجم) ثم عضوية الحارة بـ`GroupRepository.findMembership`، فالمدخل المعيب لا يكلّف قراءة من القاعدة. المنشئ دائماً هو المستخدم الموثّق.
- أخطاء القاعدة يطابقها المحوّل في fdl12: الفهرس `friend_duels_one_open_per_creator` يصير `friend_duel.creator_has_open_room` (invariant)، وقيد `friend_duels_creator_in_group` يصير `friend_duel.not_group_member` (authorization).
- مفتاح المالك `friend_duels` لا يحقق منه هذا السكربت، بل المسار (fdl17) بعد fdl15.

## 14) ما ثبّته fdl07 (من قراءة الشجرة)

- المنفذ `FriendDuelStore` يضيف `findById` (قراءة غرفة) و`addPlayer` و`removePlayer`. الأخيرتان في معاملة واحدة تقفل صف الغرفة: `addPlayer` تنقل الغرفة إلى `awaiting_approval` عند المقعد الأخير وتكتب `filled`، و`removePlayer` تعيد الممتلئة إلى `gathering` وتكتب `left`. القرار في المخزن لا في حالة الاستخدام: قراءة العدد ثم الكتابة تفتح سباقاً يترك غرفة ممتلئة في التجمّع.
- هجرة 0235 لا تحرس حذف لاعب (لا مشغّل على الحذف)، فشروط المغادرة (تجمّع أو بانتظار الموافقة، غير معلّقة وغير محذوفة) تفحصها `PostgresFriendDuelStore` نفسها تحت القفل (fdl12)، وقائمة الأخطاء في توثيق الدالتين.
- الانضمام يقبل الغرفة المتجمّعة غير المعلّقة لعضو حارتها فقط، ولا حد على عدد الغرف التي ينضم إليها (كما ثبّت fdl01). المغادرة لا تسأل عن عضوية الحارة، لأن من يغادر الحارة يبقى مقعده.
- اختيارات مني تعدّلها قبل fdl08: (ز) المنشئ لا يغادر غرفته، يلغيها في fdl08؛ (ح) الغرفة المعلّقة لا انضمام فيها ولا مغادرة، والمحذوفة «غير موجودة»؛ (ط) من ليس عضواً في الحارة يرى الغرفة «غير موجودة» لا «ممنوع»، كيلا يعرف أحد بغرفة ليس من أهلها.

## 15) ما ثبّته fdl08 (من قراءة الشجرة)

- المنفذ `FriendDuelStore` يضيف أربع دوال: `playersOf` (قراءة لاعبي الغرفة بترتيب أخذهم المقاعد، المنشئ أولاً) و`cancel` و`approve` و`reject`. الثلاث الأخيرة كتابة في معاملة تقفل صف الغرفة وتعيد فحص حالتها تحت القفل، وأخطاء كل منها في توثيقها (`friend_duel.not_found` و`suspended` و`not_cancellable` و`not_awaiting_approval` و`players_changed`).
- الموافقة بترتيب الخطة: الامتلاء (يُقرأ اللاعبون وتُسحب القرعة فقط حين يساوي عددهم حجم الغرفة، وإلا `friend_duel.not_full`)، ثم القرعة (`FriendDuelPolicy.drawSeats` و`drawTurns`، بـ`Random.secure()` ما لم يُحقن مصدر آخر)، ثم جدولة تجريبية لا تُحفظ تتحقق أن القرعة تغطي الغرفة، ثم `approve`. لا شيء يُكتب قبل `approve`، فأي رفض يترك الغرفة كما كانت.
- `approve` تكتب في معاملة واحدة: مقعد كل لاعب، ثم تحديثاً واحداً للغرفة فيه `turns` و`status = 'running'` و`approved_by` و`approved_at`، ثم `approved` في السجل. هذا ترتيب القاعدة: مشغّل المقاعد يطلب الغرفة بانتظار الموافقة، ومشغّل الغرفة يطلب كل المقاعد مقروعة و`turns` مكتوبة. على `PostgresFriendDuelStore` (fdl12) أن يلتزم به.
- السباق الوحيد: القرعة تُسحب من لاعبين قُرئوا قبل القفل. إن غادر أحدهم وأخذ مقعده آخر بين القراءة والكتابة بقيت الغرفة «بانتظار الموافقة» والحالة وحدها لا تكشف ذلك. لذلك تستلم `approve` المقاعد المسحوبة وتقارنها تحت القفل بلاعبي الغرفة الحاليين، وترفض عند الاختلاف بـ`friend_duel.players_changed` دون كتابة شيء. يعيد المالك الموافقة فتُسحب قرعة جديدة.
- المراجعة للمالك وحده: دور مشرف ثم `OwnerNotices.isOwner`، ويفشل مغلقاً (`admin.owner_only`)، كبقية مسارات المالك. أخطاء الغرفة: `friend_duel.not_found` (مفقودة) و`friend_duel.deleted` (محذوفة) و`friend_duel.suspended` (معلّقة) و`friend_duel.not_awaiting_approval` (في أي حالة أخرى). القرعة وترتيب الجولات لا يخرجان في النتيجة، وهي الغرفة وحدها.
- الإلغاء للمنشئ وحده، والغرفة متجمّعة أو بانتظار الموافقة. عضو آخر في الحارة يسمع `friend_duel.not_creator` (authorization)، ومن ليس في الحارة `friend_duel.not_found` (اختيار «ط»). المنشئ الذي غادر الحارة يلغي غرفته دون قراءة عضوية. الغرفة المعلّقة لا تُلغى (اختيار «د»)، وما بدأت أو انتهت `friend_duel.not_cancellable`. الملغاة والمرفوضة لا تُحتسب غرفةً مفتوحة، فيفتح المنشئ غيرها.
- اختيارات مني تعدّلها قبل fdl09: (ي) الرفض بلا سبب مكتوب: لا حقل له في 0235 ولا في DTO fdl05، فيسمع المنشئ السبب من المالك كما في الخطة؛ (ك) المالك لا يراجع غرفة معلّقة، يستأنفها أولاً (fdl09)؛ (ل) لا إعادة آلية للموافقة عند `players_changed`، يعيدها المالك بيده؛ (م) المالك لا يلغي غرفة نيابة عن منشئها، يرفضها أو يحذفها.

## سجل التحقق

سطر لكل سكربت: رقم السكربت | ما تحقق منه وكيف | ما لم يتحقق | علامة NK.

- fdl00–fdl02 | سطورها في `docs/checkpoints/session-log.md`، فقد سبقت هذا القسم | — | NKfdl00، NKfdl01، NKfdl02
- fdl03 | قُرئت من الشجرة: `friend_duel_policy.dart` (`parseSize` و`roundCount`)، و`group.dart` و`group_id.dart` و`h2h_league_id.dart` و`competition_id.dart` (نمط الكيان والمعرّف و`uuidPattern`)، و`errors.dart` و`result.dart`، و`0235_friend_duels.sql` (أعمدة `friend_duels` وفحوصها وحواف المشغّل). كُتب `friend_duel.dart` و`friend_duel_id.dart` واختبارهما `friend_duel_test.dart`. طُبّق الـpatch مرتين على نسخة git من الشجرة (الثانية تخطّت كل شيء)، وجُرّب السكربت ببرنامجي `dart` و`flutter` وهميين: النجاح، والإعادة، والفشل عند analyze وعند الاختبار، وحارس الشجرة المتسخة وحارس fdl02 الغائب | لم يُشغَّل Dart في بيئة الكتابة، فالتحليل والاختبار على الجهاز فقط | NKfdl03
- fdl04 | قُرئت من الشجرة: `h2h_cup_policy.dart` (`decide` و`compareLeague` و`H2hCupSide`: نمط الحضور والغياب)، و`friend_duel.dart` من fdl03 في `domain.dart`. كُتب `friend_duel_final.dart` (`FriendDuelFinalist` و`FriendDuelFinalOutcome` و`FriendDuelFinalDecision` و`FriendDuelFinal.decide`) واختباره `friend_duel_final_test.dart`، وفيه كل بند من بنود القسم 10 وحالة الغياب المزدوج والمدخلات غير المتسقة. طُبّق الـpatch مرتين على نسخة git من الشجرة بعد fdl03، وجُرّب السكربت ببرنامجي `dart` و`flutter` وهميين: النجاح، والإعادة، والفشل عند analyze وعند الاختبار، والحراس | لم يُشغَّل Dart في بيئة الكتابة؛ مصدر «النتائج الصحيحة» و«الترتيب الشهري» يُحدَّد في fdl10 | NKfdl04
- fdl05 | قُرئت من الشجرة: `h2h_league_dto.dart` (`H2hStandingDto` و`H2hRoundViewDto` وغياب `==` فيهما)، و`group_dto.dart` (نمط `schemaVersion` و`fromJson` و`toJson` والمساواة و`_listEquals`)، و`h2h_cup_dto.dart` (`outcome` و`winner_user_id`)، و`h2h_admin_dto.dart` (استيراد `package:contracts/src/...`)، و`contracts.dart` و`packages/contracts/pubspec.yaml` وقاعدة `contracts -> {shared}` في `import_lint.dart`، و`FriendDuelStatus.wireValue` و`FriendDuelFinalOutcome` في domain، والقسمين 8 و10 من الخطة. كُتب `friend_duel_dto.dart` واختباره `friend_duel_dto_test.dart` وسطر `contracts.dart`، والاختبار يمر بالـ`fromJson` و`toJson` عبر `jsonEncode` و`jsonDecode` كما تمر الاستجابة على السلك. طُبّق الـpatch مرتين على نسخة git من الشجرة (الثانية تخطّت كل شيء)، وجُرّب السكربت ببرنامجي `dart` و`flutter` وهميين: النجاح، والإعادة، والفشل عند analyze وعند الاختبار، والحراس | لم يُشغّل Dart في بيئة الكتابة، فالتحليل والاختبار على الجهاز فقط؛ مطابقة رموز `outcome` لأسماء `FriendDuelFinalOutcome` تُثبّت في fdl16 | NKfdl05
- fdl05b | على الجهاز لـfdl05: 19 اختباراً ناجحاً، و`import_lint` نظيف، ولا ملاحظة `dart analyze` في ملفّيها. قُرئت من الشجرة: `0235_friend_duels.sql` (حارس `check_friend_duel_update` وقيوده)، و`0235_friend_duels_test.sql` (مواضع التحويل إلى running)، و`0184_h2h_secret_turns.sql` (تبديل 1..capacity-1 ومنطق العدّ)، و`.github/workflows/db-tests.yml` (تُطبّق كل الهجرات ثم تُشغّل كل اختبارات SQL)، و`drawTurns` و`schedule` في `friend_duel_policy.dart` (القيم 1..size-1). كُتبت `0236_friend_duel_turns.sql` واختبارها `0236_friend_duel_turns_test.sql` وسطر في اختبار 0235. طُبّق الـpatch مرتين على نسخة git من الشجرة بعد fdl05 (الثانية تخطّت كل شيء)، وجُرّب السكربت ببرنامجين وهميين: النجاح، والإعادة، والحراس | لم يُشغّل Postgres في بيئة الكتابة ولا على الجهاز: الهجرة واختباراها (0236 و 0235 بعد تعديله) لم تُنفّذا، ويشغّلهما `db-tests.yml` بعد الدفع | NKfdl05b
- fdl06 | قُرئت من الشجرة: `create_group.dart` (نمط حالة الاستخدام)، `group_repository.dart` (`findMembership`)، `h2h_cup_store.dart` (نمط المنفذ)، `friend_duel.dart` و`friend_duel_policy.dart` (أكواد التحقق)، `0235_friend_duels.sql` (أسماء القيود)، و`test/group/fakes.dart`. كُتب `friend_duel_store.dart` و`create_friend_duel.dart` واختباره `create_friend_duel_test.dart` | لم يُشغّل Dart في بيئة الكتابة، فالتحليل والاختبار على الجهاز فقط | NKfdl06
- fdl07 | قُرئت من الشجرة: `friend_duel.dart` (`markFull` و`reopen` و`isSuspended` و`isDeleted`)، و`0235_friend_duels.sql` (مشغّلا الانضمام والتحديث، ولا حارس على حذف لاعب)، و`leave_group.dart` و`group_repository.dart` و`fakes.dart` (نمط الاستخدام والاختبار)، وملفا fdl06 (`friend_duel_store.dart` و`create_friend_duel.dart` واختباره) كما أرسلها المالك من الجهاز لأن الـzip لا يحويهما. طُبّق الـpatch مرتين على نسخة git (الثانية تخطّت كل شيء) وجُرّب السكربت ببرنامجي `dart` و`flutter` وهميين (النجاح، والإعادة، والفشل عند analyze وعند الاختبار) | لم يُشغّل Dart في بيئة الكتابة، فالتحليل والاختبار على الجهاز فقط | NKfdl07
- fdl08 | قُرئت من الشجرة: `friend_duel_store.dart` و`join_friend_duel.dart` و`leave_friend_duel.dart` و`friend_duel_fakes.dart` (fdl07 كما في الـzip)، و`friend_duel.dart` (`approve` و`reject` و`cancel` وحواف الانتقال) و`friend_duel_policy.dart` (`drawSeats` و`drawTurns` و`schedule`)، و`0235_friend_duels.sql` و`0236_friend_duel_turns.sql` (مشغّلا الغرفة واللاعبين وأسماء القيود)، و`list_owner_audit.dart` و`admin_crown_month_champions.dart` (نمط بوابة المالك)، و`run_h2h_cup.dart` (حقن `Random`)، وبروتوكول السكربتات. كُتبت `cancel_friend_duel.dart` و`review_friend_duel.dart` واختباراهما، وأربع دوال في المنفذ والمحاكي. طُبّق الـpatch مرتين على نسخة git من الشجرة (الثانية تخطّت كل شيء)، وجُرّب السكربت ببرنامجي `dart` و`flutter` وهميين: النجاح، والإعادة، والفشل عند analyze وعند الاختبار، والحراس | لم يُشغَّل Dart في بيئة الكتابة، فالتحليل والاختبار على الجهاز فقط؛ لم يُكتب محوّل Postgres بعد (fdl12) | NKfdl08
