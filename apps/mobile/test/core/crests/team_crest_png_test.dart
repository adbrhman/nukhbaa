/// The crest file the owner's picture becomes (script 401b1): a PNG under the
/// bucket's limit, scaled down and never up, transparent where the picture is,
/// and null for what is not a picture. The pictures are drawn by `dart:ui`
/// itself, so no test depends on a fixture file; each runs inside
/// `tester.runAsync` because the engine's codecs finish outside the fake
/// clock (the pattern of `share_picture_test.dart`).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/crests/club_crests.dart';
import 'package:mobile/core/crests/team_crest_png.dart';

/// A [width] x [height] PNG: a green disc on a transparent ground, or with
/// [noisy] a grid of random colours that no PNG compresses well.
Future<Uint8List> _picture(int width, int height, {bool noisy = false}) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  if (noisy) {
    const int cell = 8;
    final math.Random random = math.Random(7);
    final ui.Paint paint = ui.Paint();
    for (int y = 0; y < height; y += cell) {
      for (int x = 0; x < width; x += cell) {
        paint.color = ui.Color(0xFF000000 | random.nextInt(0x1000000));
        canvas.drawRect(
          ui.Rect.fromLTWH(
            x.toDouble(),
            y.toDouble(),
            cell.toDouble(),
            cell.toDouble(),
          ),
          paint,
        );
      }
    }
  } else {
    canvas.drawCircle(
      ui.Offset(width / 2, height / 2),
      math.min(width, height) / 2,
      ui.Paint()..color = const ui.Color(0xFF1B8A5A),
    );
  }
  final ui.Image image = await recorder.endRecording().toImage(width, height);
  final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// The width and height a PNG's header gives (IHDR, after the 8-byte
/// signature and the chunk's length and name).
(int, int) _sizeOf(Uint8List png) {
  final ByteData header = ByteData.sublistView(png);
  return (header.getUint32(16), header.getUint32(20));
}

void _test(String name, Future<void> Function() body) {
  testWidgets(name, (tester) async {
    await tester.runAsync(body);
  });
}

void main() {
  _test('a big picture is scaled to fit, with its proportions', () async {
    final Uint8List? png = await teamCrestPng(await _picture(2000, 1000));

    expect(png, isNotNull);
    expect(ClubCrests.isCrestFile(png!), isTrue);
    expect(_sizeOf(png), (512, 256));
  });

  _test('a small picture keeps its size and its transparency', () async {
    final Uint8List? png = await teamCrestPng(await _picture(64, 48));

    expect(png, isNotNull);
    expect(_sizeOf(png!), (64, 48));
    final ui.Codec codec = await ui.instantiateImageCodec(png);
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ByteData? rgba = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    int alphaAt(int x, int y) => rgba!.getUint8((y * 64 + x) * 4 + 3);
    expect(alphaAt(0, 0), 0, reason: 'the corner is outside the disc');
    expect(alphaAt(32, 24), 255, reason: 'the middle is the disc');
    frame.image.dispose();
    codec.dispose();
  });

  _test('a picture over the limit is shrunk until it fits', () async {
    final Uint8List noisy = await _picture(1024, 1024, noisy: true);

    final Uint8List? fits = await teamCrestPng(noisy);

    expect(fits, isNotNull);
    expect(fits!.length, lessThanOrEqualTo(ClubCrests.maxBytes));
    expect(ClubCrests.isCrestFile(fits), isTrue);

    // One byte less than that file allows: the next size down is taken.
    final Uint8List? tighter = await teamCrestPng(
      noisy,
      maxBytes: fits.length - 1,
    );

    expect(tighter, isNotNull);
    expect(tighter!.length, lessThan(fits.length));
    expect(_sizeOf(tighter).$1, lessThan(_sizeOf(fits).$1));
  });

  _test('null when no size fits the limit', () async {
    final Uint8List? png = await teamCrestPng(
      await _picture(64, 64),
      maxBytes: 10,
    );

    expect(png, isNull);
  });

  _test('what is not a picture is null, not a throw', () async {
    expect(
      await teamCrestPng(Uint8List.fromList(utf8.encode('not a picture'))),
      isNull,
    );
    expect(await teamCrestPng(Uint8List(0)), isNull);
  });

  _test('a failure gives its cause to onFailure', () async {
    final List<String> reasons = <String>[];

    expect(
      await teamCrestPng(
        Uint8List.fromList(utf8.encode('not a picture')),
        onFailure: reasons.add,
      ),
      isNull,
    );
    expect(
      await teamCrestPng(
        await _picture(64, 64),
        maxBytes: 10,
        onFailure: reasons.add,
      ),
      isNull,
    );

    expect(reasons, hasLength(2));
    expect(reasons.first, isNotEmpty);
    expect(reasons.first.length, lessThanOrEqualTo(160));
    expect(reasons.last, contains('limit 10'));
  });

  _test('a picture that fits never calls onFailure', () async {
    final List<String> reasons = <String>[];

    final Uint8List? png = await teamCrestPng(
      await _picture(64, 48),
      onFailure: reasons.add,
    );

    expect(png, isNotNull);
    expect(reasons, isEmpty);
  });

  test('the converter reads no size from the engine descriptor (web)', () {
    final String source = File(
      'lib/core/crests/team_crest_png.dart',
    ).readAsStringSync();

    expect(source.contains('ImageDescriptor'), isFalse);
  });
}
