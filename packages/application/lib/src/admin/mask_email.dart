/// Masks an e-mail address for an admin who holds no owner seat (R4,
/// decision d5).
///
/// The first two characters of the local part, then `***@`, then the whole
/// domain: `ahmed@example.com` becomes `ah***@example.com`. A local part of
/// two characters or fewer keeps one (`ab@example.com` becomes
/// `a***@example.com`). An address with no `@` becomes `***`. A missing
/// (`null`) or empty address stays as it is: there is nothing to hide, and
/// the admin screens keep showing the account id in its place.
///
/// The domain is what follows the last `@`, so an `@` inside a quoted local
/// part never lands in it. Characters are counted as code points, so an
/// Arabic or emoji name is never cut in half.
///
/// Pure and total: never throws.
// NKSEC06B_01
String? maskEmail(String? email) {
  if (email == null || email.isEmpty) return email;
  final int at = email.lastIndexOf('@');
  if (at < 0) return '***';
  final List<int> local = email.substring(0, at).runes.toList();
  final int shown = local.length <= 2 ? 1 : 2;
  final String head = String.fromCharCodes(local.take(shown));
  return '$head***@${email.substring(at + 1)}';
}
