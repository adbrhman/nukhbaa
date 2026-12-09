import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

void main() {
  test('PredictionReactionsDto round-trips through JSON', () {
    const dto = PredictionReactionsDto(
      reactions: [
        PredictionReactionTallyDto(
          participantId: 'p1',
          counts: {'fire': 2, 'clap': 1},
          mine: 'fire',
        ),
        PredictionReactionTallyDto(participantId: 'p2', counts: {'sad': 1}),
      ],
    );

    final back = PredictionReactionsDto.fromJson(dto.toJson());

    expect(back.reactions, hasLength(2));
    expect(back.of('p1')!.counts, {'fire': 2, 'clap': 1});
    expect(back.of('p1')!.mine, 'fire');
    expect(back.of('p1')!.total, 3);
    expect(back.of('p2')!.mine, isNull);
    expect(back.of('p3'), isNull);
    expect(dto.toJson()['schema_version'], 1);
  });

  test('a malformed answer reads as no reactions, never a guess', () {
    final dto = PredictionReactionsDto.fromJson(const {
      'reactions': [
        'not a map',
        {
          'participant_id': 'p1',
          'counts': {'fire': 'two', 'clap': 1},
        },
      ],
    });

    expect(dto.reactions.single.counts, {'clap': 1});
    expect(PredictionReactionsDto.fromJson(const {}).reactions, isEmpty);
  });

  test('PredictionReactorsDto round-trips through JSON', () {
    final dto = PredictionReactorsDto(
      reactors: [
        PredictionReactorDto(
          participantId: 'p1',
          displayName: 'Sara',
          kind: 'fire',
          reactedAt: DateTime.utc(2026, 10, 6, 19, 30),
        ),
        const PredictionReactorDto(
          participantId: 'p2',
          displayName: '',
          kind: 'sad',
        ),
      ],
    );

    final json = dto.toJson();
    final back = PredictionReactorsDto.fromJson(json);

    expect(json['schema_version'], 1);
    final rows = (json['reactors']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(rows.first['reacted_at'], '2026-10-06T19:30:00.000Z');
    expect(rows.last.containsKey('reacted_at'), isFalse);
    expect(back.reactors, hasLength(2));
    expect(back.reactors.first.displayName, 'Sara');
    expect(back.reactors.first.kind, 'fire');
    expect(back.reactors.first.reactedAt, DateTime.utc(2026, 10, 6, 19, 30));
    expect(back.reactors.last.reactedAt, isNull);
  });

  test('a malformed reactors answer reads as less, never a guess', () {
    final dto = PredictionReactorsDto.fromJson(const {
      'reactors': [
        'not a map',
        {
          'participant_id': 'p1',
          'display_name': 7,
          'kind': 'fire',
          'reacted_at': 'yesterday',
        },
      ],
    });

    expect(dto.reactors, hasLength(1));
    expect(dto.reactors.single.participantId, 'p1');
    expect(dto.reactors.single.displayName, isEmpty);
    expect(dto.reactors.single.reactedAt, isNull);
    expect(PredictionReactorsDto.fromJson(const {}).reactors, isEmpty);
  });

  test('the kinds are the closed set the server accepts', () {
    expect(predictionReactionKinds, [
      'like',
      'fire',
      'clap',
      'laugh',
      'sad',
      'shock',
    ]);
  });
}
