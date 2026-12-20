/// The retry with growing waits (script adf03b): how many attempts, which
/// waits, and when it stops. The wait is replaced, so no test sleeps.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/consent_retry.dart';

void main() {
  group('retryWithBackoff', () {
    late List<Duration> waits;

    Future<void> fakeWait(Duration delay) async => waits.add(delay);

    setUp(() => waits = <Duration>[]);

    test('a first success waits for nothing', () async {
      int calls = 0;
      final int value = await retryWithBackoff<int>(() async {
        calls++;
        return 7;
      }, wait: fakeWait);
      expect(value, 7);
      expect(calls, 1);
      expect(waits, isEmpty);
    });

    test('two failures and then a success wait 30 s and 2 min', () async {
      int calls = 0;
      final String value = await retryWithBackoff<String>(() async {
        calls++;
        if (calls < 3) throw StateError('timed out $calls');
        return 'ok';
      }, wait: fakeWait);
      expect(value, 'ok');
      expect(calls, 3);
      expect(waits, const <Duration>[
        Duration(seconds: 30),
        Duration(minutes: 2),
      ]);
    });

    test('a step that never works is tried six times and fails', () async {
      int calls = 0;
      await expectLater(
        retryWithBackoff<void>(() async {
          calls++;
          throw StateError('failure $calls');
        }, wait: fakeWait),
        throwsA(
          isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            'failure 6',
          ),
        ),
      );
      expect(calls, 6);
      expect(waits, adsRetryDelays);
    });

    test('the waits can be replaced, and none means one attempt', () async {
      int calls = 0;
      await expectLater(
        retryWithBackoff<void>(
          () async {
            calls++;
            throw StateError('failure $calls');
          },
          delays: const <Duration>[Duration(seconds: 1)],
          wait: fakeWait,
        ),
        throwsA(isA<StateError>()),
      );
      expect(calls, 2);
      expect(waits, const <Duration>[Duration(seconds: 1)]);

      calls = 0;
      waits.clear();
      await expectLater(
        retryWithBackoff<void>(
          () async {
            calls++;
            throw StateError('failure $calls');
          },
          delays: const <Duration>[],
          wait: fakeWait,
        ),
        throwsA(isA<StateError>()),
      );
      expect(calls, 1);
      expect(waits, isEmpty);
    });

    test('it stops at once when told to, with the failure', () async {
      int calls = 0;
      await expectLater(
        retryWithBackoff<void>(
          () async {
            calls++;
            throw StateError('failure $calls');
          },
          shouldStop: () => true,
          wait: fakeWait,
        ),
        throwsA(isA<StateError>()),
      );
      expect(calls, 1);
      expect(waits, isEmpty);
    });

    test('every failure is told with its attempt number', () async {
      final List<int> numbers = <int>[];
      final List<String> errors = <String>[];
      int calls = 0;
      final bool value = await retryWithBackoff<bool>(
        () async {
          calls++;
          if (calls < 3) throw StateError('timed out $calls');
          return true;
        },
        wait: fakeWait,
        onFailure: (int number, Object error) {
          numbers.add(number);
          errors.add('$error');
        },
      );
      expect(value, isTrue);
      expect(numbers, <int>[1, 2]);
      expect(errors, hasLength(2));
    });
  });
}
