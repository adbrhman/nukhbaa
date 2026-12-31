// The medallion, the podium row and the gold frame (imp05b),
// moved as they were.
part of 'champion_spotlight.dart';

/// The picture in its gold frame, a laurel wreath around it, the crown on
/// top and the place "1" underneath.
class _Medallion extends StatelessWidget {
  const _Medallion({
    required this.displayName,
    required this.bytes,
    required this.size,
    super.key,
  });

  final String displayName;
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final double badge = size * 0.26;
    return SizedBox(
      width: size * 1.3,
      height: size * 1.55,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(
            top: size * 0.3,
            child: const CustomPaint(painter: _LaurelPainter()),
          ),
          Positioned(
            top: size * 0.33,
            child: ChampionFramedPhoto(
              displayName: displayName,
              bytes: bytes,
              size: size,
            ),
          ),
          Positioned(top: 0, child: ChampionCrown(size: size * 0.52)),
          Positioned(
            bottom: 0,
            child: Container(
              width: badge,
              height: badge,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[_gold, _goldDeep],
                ),
                border: Border.all(color: _navy, width: 2),
              ),
              child: Text(
                '1',
                style: TextStyle(
                  color: _navy,
                  fontWeight: FontWeight.w900,
                  fontSize: badge * 0.55,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The month's second and third places under the champion (0191): a
/// smaller picture each, framed in silver and bronze, the place, the name,
/// the points and the accuracy. The prize stays the champion's alone.
class ChampionPodiumRow extends ConsumerWidget {
  /// Creates the row for [podium] (the places of one month).
  const ChampionPodiumRow({
    required this.podium,
    required this.keyPrefix,
    this.previewPhotos = const <String, Uint8List>{},
    super.key,
  });

  /// The places, by place.
  final List<MonthPodiumDto> podium;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// Pictures still on the admin's device, by user id.
  final Map<String, Uint8List> previewPhotos;

  static const Color _silver = Color(0xFFC9D1DC);
  static const Color _silverDeep = Color(0xFF8E99A8);
  static const Color _bronze = Color(0xFFD9955B);
  static const Color _bronzeDeep = Color(0xFF9A5B2E);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      key: Key('$keyPrefix.podium'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final MonthPodiumDto place in podium)
          Expanded(child: _place(context, ref, place)),
      ],
    );
  }

  Widget _place(BuildContext context, WidgetRef ref, MonthPodiumDto place) {
    final bool second = place.place == 2;
    final Color light = second ? _silver : _bronze;
    final Color deep = second ? _silverDeep : _bronzeDeep;
    final Uint8List? local = previewPhotos[place.userId];
    final String? path = place.photoUrl ?? place.avatarUrl;
    final Uint8List? bytes =
        local ??
        (path == null ? null : ref.watch(avatarBytesProvider(path)).value);
    final String trimmed = place.displayName.trim();
    final int? accuracy = place.accuracyPercent;
    const double size = 64;
    return Column(
      key: Key('$keyPrefix.podium.${place.place}'),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: size,
          height: size + 12,
          child: Stack(
            alignment: Alignment.topCenter,
            children: <Widget>[
              Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[light, deep, light],
                  ),
                ),
                child: ClipOval(
                  child: bytes == null
                      ? Container(
                          color: _navyRaised,
                          alignment: Alignment.center,
                          child: Text(
                            trimmed.isEmpty ? '?' : trimmed.substring(0, 1),
                            style: TextStyle(
                              color: light,
                              fontWeight: FontWeight.w800,
                              fontSize: size * 0.36,
                            ),
                          ),
                        )
                      : Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) =>
                              Container(color: _navyRaised),
                        ),
                ),
              ),
              Positioned(
                bottom: 0,
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: light,
                    border: Border.all(color: _navy, width: 2),
                  ),
                  child: Text(
                    '${place.place}',
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.w900,
                      fontSize: size * 0.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          second ? 'المركز الثاني' : 'المركز الثالث',
          style: context.text.labelSmall?.copyWith(
            color: light,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          place.displayName,
          key: Key('$keyPrefix.podium.${place.place}.name'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: _white,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          accuracy == null
              ? '${place.points} نقطة'
              : '${place.points} نقطة · دقة \u200E$accuracy%',
          style: context.text.labelSmall?.copyWith(color: _muted),
        ),
      ],
    );
  }
}

/// A picture in a round gold frame with its own soft light, the name's first
/// letter standing in when there is no picture.
class ChampionFramedPhoto extends StatelessWidget {
  /// Creates the frame, [size] across.
  const ChampionFramedPhoto({
    required this.displayName,
    required this.bytes,
    required this.size,
    super.key,
  });

  /// Whose picture it is (the fallback letter).
  final String displayName;

  /// The picture, or null for the letter.
  final Uint8List? bytes;

  /// The frame's outer diameter.
  final double size;

  @override
  Widget build(BuildContext context) {
    final String trimmed = displayName.trim();
    final Widget letter = Container(
      color: _navyRaised,
      alignment: Alignment.center,
      child: Text(
        trimmed.isEmpty ? '?' : trimmed.substring(0, 1).toUpperCase(),
        style: TextStyle(
          color: _gold,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
        ),
      ),
    );
    final Uint8List? picture = bytes;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.05),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[_gold, _goldDeep, _gold],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: _gold.withValues(alpha: 0.45),
            blurRadius: size * 0.35,
            spreadRadius: size * 0.02,
          ),
        ],
      ),
      child: ClipOval(
        child: picture == null
            ? letter
            : Image.memory(
                picture,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => letter,
              ),
      ),
    );
  }
}
