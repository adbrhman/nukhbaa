/// A format check for an email address, one rule for every layer.
library;

// Dot-separated atoms of the characters RFC 5322 allows in a local part.
final RegExp _local = RegExp(
  r"^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+(\.[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+)*$",
);

// A host label: letters, digits and inner hyphens, 1 to 63 long.
final RegExp _label = RegExp(
  r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$',
);

// A top-level domain: letters only, at least two (so `gmailcom` is no host).
final RegExp _tld = RegExp(r'^[A-Za-z]{2,63}$');

/// Whether [raw] is shaped like a deliverable email address: one `@`, a
/// local part, and a dotted host that ends in a real top-level domain.
///
/// This catches typos such as `name@gmailcom`; it cannot tell whether the
/// mailbox exists -- only the confirmation link does.
bool isWellFormedEmail(String raw) {
  final String email = raw.trim();
  if (email.length > 254) return false;
  final int at = email.indexOf('@');
  if (at < 1 || at != email.lastIndexOf('@')) return false;
  final String local = email.substring(0, at);
  if (local.length > 64 || !_local.hasMatch(local)) return false;
  final List<String> labels = email.substring(at + 1).split('.');
  if (labels.length < 2) return false;
  return labels.every(_label.hasMatch) && _tld.hasMatch(labels.last);
}
