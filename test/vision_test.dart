import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:test/test.dart';
import 'package:wild_ai_engine/wild_ai_engine.dart';

Uint8List makeSyntheticBattleScreenshot({
  bool includeEnemies = true,
  bool includeHud = true,
}) {
  final frame = img.Image(width: 320, height: 720);
  img.fill(frame, color: img.ColorRgb8(18, 24, 28));

  if (includeHud) {
    // Approximate the red HP and blue MP panels in the provided portrait UI.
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
  }

  if (includeEnemies) {
    // Two thin red health bars in the central battlefield lane.
    img.fillRect(
      frame,
      x1: 52,
      y1: 220,
      x2: 76,
      y2: 223,
      color: img.ColorRgb8(210, 35, 42),
    );
    img.fillRect(
      frame,
      x1: 188,
      y1: 350,
      x2: 215,
      y2: 353,
      color: img.ColorRgb8(210, 35, 42),
    );
  }

  return img.encodePng(frame);
}

void main() {
  group('Wild Castle screenshot vision', () {
    test('detects HUD and red enemy health-bar candidates', () {
      final report = WildCastleVision().analyze(
        makeSyntheticBattleScreenshot(),
      );

      expect(report.isLikelyGameScreen, isTrue);
      expect(report.hudConfidence, greaterThan(0));
      expect(report.visibleEnemyCount, 2);
      expect(report.enemies.first.distanceToCastle,
          greaterThan(report.enemies.last.distanceToCastle));
    });

    test('does not call a screen a game screen without both HUD colors', () {
      final report = WildCastleVision().analyze(
        makeSyntheticBattleScreenshot(includeHud: false),
      );

      expect(report.isLikelyGameScreen, isFalse);
      expect(report.visibleEnemyCount, 0);
    });

    test('does not invent castle HP or mana from the player HUD', () {
      final report = WildCastleVision().analyze(
        makeSyntheticBattleScreenshot(),
      );
      final observation = report.toObservation();

      expect(observation.enemyCountKnown, isTrue);
      expect(observation.waveKnown, isFalse);
      expect(observation.castleHpKnown, isFalse);
      expect(observation.manaKnown, isFalse);
      expect(observation.skillReadinessKnown, isFalse);
      expect(observation.stateKey, contains('unknown|unknown|unknown'));
      expect(observation.castleHpRatio, 0);
      expect(observation.manaRatio, 0);
    });

    test('rejects invalid and oversized screenshot data', () {
      final vision = WildCastleVision();
      expect(
        () => vision.analyze(Uint8List.fromList([1, 2, 3, 4])),
        throwsFormatException,
      );
      expect(
        () => vision.analyze(Uint8List(12 * 1024 * 1024 + 1)),
        throwsFormatException,
      );
    });
  });
}
