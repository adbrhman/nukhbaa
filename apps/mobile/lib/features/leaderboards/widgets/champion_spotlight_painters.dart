// The ribbons, the laurel and the confetti (imp05b), moved as they were.
part of 'champion_spotlight.dart';

/// Gold light from the top and two ribbons sweeping across, with sparkles.
class _RibbonsPainter extends CustomPainter {
  const _RibbonsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Rect all = Offset.zero & size;

    canvas.drawRect(
      all,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.45, -0.2),
          radius: 0.8,
          colors: <Color>[
            _gold.withValues(alpha: 0.18),
            _gold.withValues(alpha: 0),
          ],
        ).createShader(all),
    );

    final Paint ribbon = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final (double y0, double y1, double width, double alpha)
        in <(double, double, double, double)>[
          (0.05, 0.35, 0.05, 0.35),
          (0.85, 0.6, 0.04, 0.28),
        ]) {
      ribbon
        ..strokeWidth = h * width
        ..shader = LinearGradient(
          colors: <Color>[
            _goldDeep.withValues(alpha: 0),
            _gold.withValues(alpha: alpha),
            _goldDeep.withValues(alpha: 0),
          ],
        ).createShader(all);
      final Path path = Path()
        ..moveTo(-w * 0.05, h * y0)
        ..cubicTo(
          w * 0.3,
          h * (y0 + 0.25),
          w * 0.6,
          h * (y1 - 0.25),
          w * 1.05,
          h * y1,
        );
      canvas.drawPath(path, ribbon);
    }

    final math.Random random = math.Random(3);
    final Paint sparkle = Paint();
    for (int i = 0; i < 26; i++) {
      final Offset at = Offset(
        random.nextDouble() * w,
        random.nextDouble() * h,
      );
      sparkle.color = _gold.withValues(alpha: 0.25 + random.nextDouble() * 0.5);
      canvas.drawCircle(at, 0.8 + random.nextDouble() * 1.6, sparkle);
    }
  }

  @override
  bool shouldRepaint(_RibbonsPainter oldDelegate) => false;
}

/// Two laurel branches curving up either side of the picture.
class _LaurelPainter extends CustomPainter {
  const _LaurelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height * 0.42);
    final double r = size.width * 0.47;
    final Paint leaf = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[_gold, _goldDeep],
      ).createShader(Offset.zero & size);
    final Paint stem = Paint()
      ..color = _goldDeep
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.012;

    // Screen angles (y down): 90 degrees is straight down. The left branch
    // climbs from just left of the bottom to the upper left; the right one
    // mirrors it.
    const double from = 100 * math.pi / 180;
    const double to = 220 * math.pi / 180;
    for (final bool left in <bool>[true, false]) {
      Offset at(double a) {
        final double angle = left ? a : math.pi - a;
        return center + Offset(math.cos(angle), math.sin(angle)) * r;
      }

      final Path branch = Path()..moveTo(at(from).dx, at(from).dy);
      for (int i = 1; i <= 24; i++) {
        final Offset p = at(from + (to - from) * i / 24);
        branch.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(branch, stem);

      const int leaves = 7;
      for (int i = 0; i < leaves; i++) {
        final double a = from + (to - from) * (i + 0.5) / leaves;
        final double angle = left ? a : math.pi - a;
        final Offset p = at(a);
        for (final double out in <double>[-1, 1]) {
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(angle + out * 0.5);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(out * r * 0.06, 0),
              width: r * 0.09,
              height: r * 0.2,
            ),
            leaf,
          );
          canvas.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(_LaurelPainter oldDelegate) => false;
}

/// A light shower of paper pieces, falling once over the hero and fading
/// out. The pieces are fixed (a seeded sequence), so a repaint never
/// reshuffles them mid-fall.
class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.progress, required this.running});

  static final List<_Piece> _pieces = _Piece.sequence(28);
  static const List<Color> _colors = <Color>[
    _gold,
    _white,
    _goldDeep,
    AppColors.primaryLight,
  ];

  final double progress;
  final bool running;

  @override
  void paint(Canvas canvas, Size size) {
    if (!running || progress <= 0 || progress >= 1) return;
    final double fade = progress < 0.75 ? 1 : (1 - progress) / 0.25;
    final Paint paint = Paint();
    for (final _Piece piece in _pieces) {
      final double local = ((progress - piece.delay) / (1 - piece.delay)).clamp(
        0.0,
        1.0,
      );
      if (local <= 0) continue;
      final double x =
          (piece.x + math.sin(local * math.pi * 2 * piece.sway) * 0.03) *
          size.width;
      final double y = (-0.1 + local * 1.2) * size.height;
      paint.color = _colors[piece.color % _colors.length].withValues(
        alpha: 0.85 * fade,
      );
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(piece.spin * local * math.pi * 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: piece.width,
            height: piece.width * 0.45,
          ),
          const Radius.circular(1),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.running != running;
}

class _Piece {
  const _Piece({
    required this.x,
    required this.delay,
    required this.sway,
    required this.spin,
    required this.width,
    required this.color,
  });

  static List<_Piece> sequence(int count) {
    final math.Random random = math.Random(9);
    return <_Piece>[
      for (int i = 0; i < count; i++)
        _Piece(
          x: random.nextDouble(),
          delay: random.nextDouble() * 0.35,
          sway: 0.5 + random.nextDouble(),
          spin: 0.5 + random.nextDouble() * 1.5,
          width: 5 + random.nextDouble() * 4,
          color: i,
        ),
    ];
  }

  final double x;
  final double delay;
  final double sway;
  final double spin;
  final double width;
  final int color;
}
