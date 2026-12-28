import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:test/test.dart';

void main() {
  const first = UserId('00000000-0000-4000-8000-000000000001');
  final many = <UserId>[
    for (var i = 0; i < 1000; i++)
      UserId('00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}'),
  ];

  bool inside(UserId user, int percent) =>
      ownerRolloutIncludes(key: 'friend_duels', user: user, percent: percent);

  test('a player keeps the same place on every run', () {
    expect(ownerRolloutBucket(key: 'friend_duels', user: first), 34);
    expect(ownerRolloutBucket(key: 'chat', user: first), 80);
  });

  test('0 lets nobody in and 100 everybody', () {
    expect(many.where((user) => inside(user, 0)), isEmpty);
    expect(many.where((user) => inside(user, 100)), hasLength(many.length));
  });

  test('a wider share keeps everyone already inside', () {
    final narrow = many.where((user) => inside(user, 25)).toSet();
    final wide = many.where((user) => inside(user, 60)).toSet();

    expect(narrow.length, inInclusiveRange(200, 300));
    expect(wide.containsAll(narrow), isTrue);
  });
}
