import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

// NKrxr02b1_01
/// Script rxr02b1: the reactor's name on a `prediction_reaction` notification
/// survives the wire and stays optional for every other kind.
void main() {
  const NotificationDto named = NotificationDto(
    id: 'n-1',
    recipientId: 'u-1',
    kind: 'prediction_reaction',
    read: false,
    createdAt: '2026-12-08T19:52:00.000Z',
    actorUserId: 'u-2',
    fixtureId: 'f-1',
    actorName: 'Ahmad',
  );
  const NotificationDto unnamed = NotificationDto(
    id: 'n-1',
    recipientId: 'u-1',
    kind: 'prediction_reaction',
    read: false,
    createdAt: '2026-12-08T19:52:00.000Z',
    actorUserId: 'u-2',
    fixtureId: 'f-1',
  );

  Map<String, Object?> overTheWire(Map<String, Object?> json) =>
      jsonDecode(jsonEncode(json)) as Map<String, Object?>;

  test('the schema version is 3 once actor_name exists', () {
    expect(NotificationDto.currentSchemaVersion, 3);
    expect(named.schemaVersion, 3);
  });

  test('actor_name is written and read back', () {
    final json = overTheWire(named.toJson());
    expect(json['actor_name'], 'Ahmad');
    expect(NotificationDto.fromJson(json), named);
  });

  test('a null name is omitted from the JSON', () {
    expect(unnamed.toJson().containsKey('actor_name'), isFalse);
  });

  test('a v2 payload without actor_name parses with a null name', () {
    final old = NotificationDto.fromJson(<String, Object?>{
      'schema_version': 2,
      'id': 'n-1',
      'recipient_id': 'u-1',
      'kind': 'prediction_reaction',
      'read': false,
      'created_at': '2026-12-08T19:52:00.000Z',
      'actor_user_id': 'u-2',
      'fixture_id': 'f-1',
    });
    expect(old.actorName, isNull);
    expect(old.schemaVersion, 2);
    expect(old.actorUserId, 'u-2');
  });

  test('two notifications that differ only by name are not equal', () {
    expect(named == unnamed, isFalse);
    expect(named.hashCode == unnamed.hashCode, isFalse);
  });

  test('the list DTO carries the name through its items', () {
    const NotificationListDto list = NotificationListDto(
      recipientId: 'u-1',
      notifications: <NotificationDto>[named],
      unreadCount: 1,
    );
    final back = NotificationListDto.fromJson(overTheWire(list.toJson()));
    expect(back.notifications.single.actorName, 'Ahmad');
    expect(back, list);
  });
}
