import 'package:shared/shared.dart';
import 'package:test/test.dart';

void main() {
  test('a normal address is well formed', () {
    for (final String email in <String>[
      'abdulrhman@gmail.com',
      ' a.b+tag@mail.example.co.uk ',
      'x_y-z@sub-domain.org',
    ]) {
      expect(isWellFormedEmail(email), isTrue, reason: email);
    }
  });

  test('a host without a dot, or a malformed address, is refused', () {
    for (final String email in <String>[
      'abdulrhman@gmailcom',
      'abdulrhman@gmail.',
      'abdulrhman@.com',
      'abdulrhman@gmail..com',
      'abdulrhman@gmail.c',
      'abdulrhman@gmail.123',
      '@gmail.com',
      'abdulrhman',
      'a@b@gmail.com',
      'a b@gmail.com',
      '.a@gmail.com',
      'a..b@gmail.com',
      'a@-gmail.com',
      '',
    ]) {
      expect(isWellFormedEmail(email), isFalse, reason: email);
    }
  });
}
