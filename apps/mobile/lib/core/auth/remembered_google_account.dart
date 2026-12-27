/// The last Google account that signed in on this phone (NKgac01), so the
/// sign-in form can offer "المواصلة باسم ..." as Google's web button does.
///
/// Only the name and the e-mail, for drawing the button: no token is kept,
/// and tapping still opens Google's own account picker.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The name and e-mail shown on the button.
final class RememberedGoogleAccount {
  /// Creates the account.
  const RememberedGoogleAccount({required this.name, required this.email});

  /// The first name, or the best Google gave.
  final String name;

  /// The account's e-mail.
  final String email;

  /// Reads the profile claims of a Google ID token, for display only (the
  /// server is the one that verifies the token). Null when they are not
  /// there.
  static RememberedGoogleAccount? fromIdToken(String idToken) {
    final List<String> parts = idToken.split('.');
    if (parts.length != 3) return null;
    try {
      return fromJson(
        jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        ),
      );
    } on FormatException {
      return null;
    }
  }

  /// Reads claims or a stored value; null without an e-mail.
  static RememberedGoogleAccount? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final Object? email = json['email'];
    if (email is! String || email.isEmpty) return null;
    final String name = <Object?>[json['given_name'], json['name']]
        .whereType<String>()
        .map((String value) => value.trim())
        .firstWhere(
          (String value) => value.isNotEmpty,
          orElse: () => email.split('@').first,
        );
    return RememberedGoogleAccount(name: name, email: email);
  }

  /// The stored form, readable by [fromJson].
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'email': email,
  };
}

/// Where the account is kept.
abstract interface class RememberedGoogleAccountStore {
  /// The account kept, or null.
  Future<RememberedGoogleAccount?> read();

  /// Keeps [account], replacing an older one.
  Future<void> write(RememberedGoogleAccount account);

  /// Forgets the account when it is [email]'s.
  Future<void> forget(String email);
}

/// [RememberedGoogleAccountStore] over the platform secure storage. It never
/// throws: this is a convenience and never blocks signing in. The web keeps
/// nothing, its button is Google's own.
class SecureRememberedGoogleAccountStore
    implements RememberedGoogleAccountStore {
  /// Creates a store over [storage].
  const SecureRememberedGoogleAccountStore({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const String _key = 'nukhba.google_account';

  final FlutterSecureStorage _storage;

  @override
  Future<RememberedGoogleAccount?> read() async {
    if (kIsWeb) return null;
    try {
      final String? raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return null;
      return RememberedGoogleAccount.fromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(RememberedGoogleAccount account) async {
    if (kIsWeb) return;
    try {
      await _storage.write(key: _key, value: jsonEncode(account.toJson()));
    } on Object {
      // See the class comment.
    }
  }

  @override
  Future<void> forget(String email) async {
    if ((await read())?.email.toLowerCase() != email.trim().toLowerCase()) {
      return;
    }
    try {
      await _storage.delete(key: _key);
    } on Object {
      // See the class comment.
    }
  }
}

/// An in-memory [RememberedGoogleAccountStore] for tests.
class InMemoryRememberedGoogleAccountStore
    implements RememberedGoogleAccountStore {
  /// Creates a store holding [account].
  InMemoryRememberedGoogleAccountStore([this.account]);

  /// What is kept.
  RememberedGoogleAccount? account;

  @override
  Future<RememberedGoogleAccount?> read() async => account;

  @override
  Future<void> write(RememberedGoogleAccount value) async => account = value;

  @override
  Future<void> forget(String email) async {
    if (account?.email.toLowerCase() == email.trim().toLowerCase()) {
      account = null;
    }
  }
}

/// Where the last Google account is kept.
final rememberedGoogleAccountStoreProvider =
    Provider<RememberedGoogleAccountStore>(
      (ref) => const SecureRememberedGoogleAccountStore(),
    );

/// The account the sign-in form draws on the button.
final rememberedGoogleAccountProvider =
    FutureProvider.autoDispose<RememberedGoogleAccount?>(
      (ref) => ref.watch(rememberedGoogleAccountStoreProvider).read(),
    );
