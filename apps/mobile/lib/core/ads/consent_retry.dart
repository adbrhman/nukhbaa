/// Trying again a step that failed for a moment (script adf03b,
/// 2026-12-20).
///
/// The consent state update of the ads chain times out on some phones ("The
/// server timed out", 140 reports in the error log), and after that failure
/// the SDK does not know the consent state, so ads are not asked for. This
/// file holds only the waiting-and-trying part, with nothing of the ads SDK
/// in it, so it is tested without the plugin. Nothing calls it yet
/// (adf03c).
///
/// An ad request is never retried with it: a banner that fails with code 3
/// ("Account not approved yet") fails because of the AdMob account, and
/// asking again could only lower the fill rate.
library;

/// The waits before the second, third and later attempts: 30 seconds, 2
/// minutes, 10 minutes, then half an hour twice. That makes six attempts at
/// most in one run of the app.
const List<Duration> adsRetryDelays = <Duration>[
  Duration(seconds: 30),
  Duration(minutes: 2),
  Duration(minutes: 10),
  Duration(minutes: 30),
  Duration(minutes: 30),
];

Future<void> _defaultWait(Duration delay) => Future<void>.delayed(delay);

/// Runs [attempt] until it succeeds or the [delays] are used up, waiting
/// `delays[n]` after the n-th failure. The last failure is rethrown, and so
/// is any failure once [shouldStop] answers yes (for example when the app
/// no longer needs the answer). [onFailure] hears every failure with its
/// attempt number, counted from 1.
///
/// [wait] replaces the real wait in tests, so no test sleeps.
Future<T> retryWithBackoff<T>(
  Future<T> Function() attempt, {
  List<Duration> delays = adsRetryDelays,
  Future<void> Function(Duration delay) wait = _defaultWait,
  bool Function()? shouldStop,
  void Function(int attemptNumber, Object error)? onFailure,
}) async {
  int attempts = 0;
  while (true) {
    attempts++;
    try {
      return await attempt();
    } on Object catch (error) {
      onFailure?.call(attempts, error);
      final bool stop = shouldStop?.call() ?? false;
      if (stop || attempts > delays.length) rethrow;
    }
    await wait(delays[attempts - 1]);
  }
}
