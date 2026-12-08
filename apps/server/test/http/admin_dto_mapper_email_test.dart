import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/http/admin_dto_mapper.dart';
import 'package:server/http/admin_user_prediction_dto_mapper.dart';
import 'package:test/test.dart';

User _user({String? email = 'target@example.com'}) => User(
  id: const UserId('c1c1c1c1-c1c1-c1c1-c1c1-c1c1c1c1c1c1'),
  email: email,
  displayName: 'Human',
  role: PlatformRole.user,
  status: UserStatus.active,
);

AdminUserPredictionHistory _history(User user) => AdminUserPredictionHistory(
  user: user,
  predictions: const <AdminUserPrediction>[],
  predictionCount: 0,
  exactCount: 0,
  correctDoubleCount: 0,
  totalPoints: 0,
);

void main() {
  group('userSummaryToDto', () {
    test('masks the address unless the caller may read it whole', () {
      expect(
        userSummaryToDto(_user(), fullEmail: false).email,
        'ta***@example.com',
      );
    });

    test('keeps the address whole for a caller who may read it', () {
      expect(
        userSummaryToDto(_user(), fullEmail: true).email,
        'target@example.com',
      );
    });

    test('a missing address stays missing either way', () {
      expect(
        userSummaryToDto(_user(email: null), fullEmail: false).email,
        isNull,
      );
      expect(
        userSummaryToDto(_user(email: null), fullEmail: true).email,
        isNull,
      );
    });

    test('the rest of the row is not touched by the mask', () {
      final dto = userSummaryToDto(_user(), fullEmail: false);

      expect(dto.id, 'c1c1c1c1-c1c1-c1c1-c1c1-c1c1c1c1c1c1');
      expect(dto.displayName, 'Human');
      expect(dto.status, 'active');
    });
  });

  group('userListJson', () {
    test('masks every row', () {
      final json = userListJson([
        _user(),
        _user(email: 'other@example.com'),
      ], fullEmail: false);

      final rows = (json['users']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(rows.map((r) => r['email']), [
        'ta***@example.com',
        'ot***@example.com',
      ]);
    });

    test('keeps every row whole for an owner seat', () {
      final json = userListJson([_user()], fullEmail: true);

      final rows = (json['users']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(rows.single['email'], 'target@example.com');
    });
  });

  group('adminUserPredictionHistoryToDto', () {
    test('masks the player address unless the caller may read it whole', () {
      final dto = adminUserPredictionHistoryToDto(
        _history(_user()),
        fullEmail: false,
      );

      expect(dto.user.email, 'ta***@example.com');
    });

    test('keeps it whole for an owner seat', () {
      final dto = adminUserPredictionHistoryToDto(
        _history(_user()),
        fullEmail: true,
      );

      expect(dto.user.email, 'target@example.com');
    });
  });
}
