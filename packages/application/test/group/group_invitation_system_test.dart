import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:test/test.dart';

const _group = '11111111-1111-1111-1111-111111111111';
const _owner = '21111111-1111-1111-1111-111111111111';
const _friend = '22222222-1111-1111-1111-111111111111';

void main() {
  group('GroupInvitation system', () {
    test('an invitation is to a monthly league unless it names a system', () {
      final invitation = GroupInvitation(
        id: 'i-1',
        groupId: const GroupId(_group),
        groupName: 'The Circle',
        inviterUserId: const UserId(_owner),
        inviterName: 'Owner',
        inviteeUserId: const UserId(_friend),
        status: GroupInvitationStatus.pending,
        createdAt: DateTime.utc(2026, 12, 14, 9),
      );
      expect(invitation.system, GroupSystem.monthly);
    });

    test('an invitation carries the system of its league', () {
      final invitation = GroupInvitation(
        id: 'i-2',
        groupId: const GroupId(_group),
        groupName: 'The Circle',
        inviterUserId: const UserId(_owner),
        inviterName: 'Owner',
        inviteeUserId: const UserId(_friend),
        status: GroupInvitationStatus.pending,
        createdAt: DateTime.utc(2026, 12, 14, 9),
        system: GroupSystem.duels,
      );
      expect(invitation.system, GroupSystem.duels);
    });
  });
}
