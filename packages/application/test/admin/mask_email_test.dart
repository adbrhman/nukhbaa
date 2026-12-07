import 'package:application/application.dart';
import 'package:test/test.dart';

void main() {
  test('keeps two characters of the local part and the whole domain', () {
    expect(maskEmail('ahmed@example.com'), 'ah***@example.com');
    expect(maskEmail('abc@x.io'), 'ab***@x.io');
  });

  test('a local part of two characters or fewer keeps one', () {
    expect(maskEmail('ab@example.com'), 'a***@example.com');
    expect(maskEmail('a@example.com'), 'a***@example.com');
  });

  test('an empty local part shows nothing of it', () {
    expect(maskEmail('@example.com'), '***@example.com');
  });

  test('an address with no at sign becomes three stars', () {
    expect(maskEmail('not-an-email'), '***');
    expect(maskEmail('  '), '***');
  });

  test('a missing or empty address stays as it is', () {
    expect(maskEmail(null), isNull);
    expect(maskEmail(''), '');
  });

  test('the case of the characters is kept', () {
    expect(maskEmail('Ahmed@Example.COM'), 'Ah***@Example.COM');
  });

  test('the domain is what follows the last at sign', () {
    expect(maskEmail('a@b@c.com'), 'a@***@c.com');
  });

  test('characters are counted as code points, never cut in half', () {
    expect(
      maskEmail('\u0623\u062d\u0645\u062f@example.com'),
      '\u0623\u062d***@example.com',
    );
    expect(
      maskEmail('\u{1F600}\u{1F600}\u{1F600}@x.com'),
      '\u{1F600}\u{1F600}***@x.com',
    );
  });

  test('a long local part never shows more than two characters', () {
    final masked = maskEmail('abcdefghijklmnop@example.com')!;

    expect(masked, 'ab***@example.com');
    expect(masked, isNot(contains('abc')));
  });
}
