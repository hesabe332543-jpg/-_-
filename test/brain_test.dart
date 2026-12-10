import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:test/test.dart';
import 'package:wild_ai_engine/wild_ai_engine.dart';

Uint8List _battleFrame() {
  final frame = img.Image(width: 320, height: 720);
  img.fill(frame, color: img.ColorRgb8(18, 24, 28));
  img.fillRect(
    frame,
    x1: 138,
    y1: 61,
    x2: 229,
    y2: 103,
    color: img.ColorRgb8(220, 42, 46),
  );
  img.fillRect(
    frame,
    x1: 231,
    y1: 61,
    x2: 318,
    y2: 103,
    color: img.ColorRgb8(35, 145, 220),
  );
  img.fillRect(
    frame,
    x1: 52,
    y1: 220,
    x2: 76,
    y2: 223,
    color: img.ColorRgb8(210, 35, 42),
  );
  return img.encodePng(frame);
}

void main() {
  test('screenshot analysis is connected to the decision engine', () {
    final brain = WildCastleBrain(
      engine: WildAiEngine(),
    );

    final result = brain.decideFromScreenshot(
      _battleFrame(),
      availableActions: const [
        CandidateAction(id: 'wait', kind: ActionKind.wait),
      ],
      explore: false,
    );

    expect(result.vision.isLikelyGameScreen, isTrue);
    expect(result.vision.visibleEnemyCount, 1);
    expect(result.observation.enemies.length, 1);
    expect(result.action.id, 'wait');
  });

  test('unknown screenshot layout returns safe wait action', () {
    final frame = img.Image(width: 320, height: 720);
    img.fill(frame, color: img.ColorRgb8(30, 30, 30));
    final brain = WildCastleBrain();

    const skill = CandidateAction(
      id: 'skill_area',
      kind: ActionKind.useSkill,
      skillId: 'area',
      tags: {'area'},
    );

    final result = brain.decideFromScreenshot(
      img.encodePng(frame),
      availableActions: const [skill],
      explore: true,
    );

    expect(result.vision.isLikelyGameScreen, isFalse);
    expect(result.action.id, 'wait');
  });
}
