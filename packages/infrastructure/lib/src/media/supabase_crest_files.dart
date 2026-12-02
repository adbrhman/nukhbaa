import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:http/http.dart' as http;
import 'package:infrastructure/src/support/supabase_image_store.dart';
import 'package:shared/shared.dart';

/// The public bucket the club crests are read from (migration 0210).
const String crestsBucket = 'crests';

/// The bucket's public address for the project [ref]: a crest's URL is
/// this followed by its object path.
String crestsPublicBase(String ref) =>
    'https://$ref.supabase.co/storage/v1/object/public/$crestsBucket/';

/// [CrestFileEraser] and [CrestFileUploader] over Supabase Storage
/// (scripts 265 and 398b): the support pictures' REST client on the bucket
/// `crests`, with the project's secret key, which only this server holds.
final class SupabaseCrestFiles implements CrestFileEraser, CrestFileUploader {
  /// Creates the files adapter over [_store].
  const SupabaseCrestFiles(this._store);

  /// The eraser for [env], or null without `NUKHBA_SUPABASE_SERVICE_KEY` or
  /// `NUKHBA_SUPABASE_PROJECT_REF`.
  static SupabaseCrestFiles? fromEnv(
    Map<String, String> env,
    http.Client httpClient,
  ) {
    final String key = (env['NUKHBA_SUPABASE_SERVICE_KEY'] ?? '').trim();
    final String ref = (env['NUKHBA_SUPABASE_PROJECT_REF'] ?? '').trim();
    if (key.isEmpty || ref.isEmpty) return null;
    return SupabaseCrestFiles(
      SupabaseStorageImageStore(
        storageUri: Uri.parse('https://$ref.supabase.co/storage/v1/'),
        serviceKey: key,
        httpClient: httpClient,
        bucket: crestsBucket,
      ),
    );
  }

  final SupabaseStorageImageStore _store;

  @override
  Future<Result<void>> erase(String objectPath) =>
      _store.erase(<String>[objectPath]);

  /// A crest is a PNG, whatever the path: migration 0210 and the bucket
  /// accept nothing else, and the use case has already checked the bytes.
  /// The path ends in 8 hex digits of the file's own content, so a
  /// year-long cache on it is safe: a new crest is a new path.
  @override
  Future<Result<void>> put(String objectPath, Uint8List bytes) =>
      _store.put(objectPath, bytes, 'image/png');
}
