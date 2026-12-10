import 'dart:collection';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'state.dart';

/// Normalized screen regions tuned for the portrait Wild Castle screenshots
/// provided for this project. All values are fractions of image width/height.
class WildCastleVisionConfig {
  const WildCastleVisionConfig({
    this.analysisWidth = 320,
    this.maxInputBytes = 12 * 1024 * 1024,
    this.maxInputPixels = 12000000,
    this.hudTop = 0.085,
    this.hudBottom = 0.145,
    this.hpLeft = 0.43,
    this.hpRight = 0.72,
    this.mpLeft = 0.72,
    this.mpRight = 0.995,
    this.enemyTop = 0.18,
    this.enemyBottom = 0.66,
    this.defenseLine = 0.73,
    this.minEnemyBarWidth = 0.018,
    this.maxEnemyBarWidth = 0.18,
    this.maxEnemyBarHeight = 0.012,
    this.minHudRedRatio = 0.035,
    this.minHudBlueRatio = 0.10,
  })  : assert(analysisWidth >= 160),
        assert(maxInputBytes > 0),
        assert(maxInputPixels > 0);

  final int analysisWidth;
  final int maxInputBytes;
  final int maxInputPixels;

  final double hudTop;
  final double hudBottom;
  final double hpLeft;
  final double hpRight;
  final double mpLeft;
  final double mpRight;

  final double enemyTop;
  final double enemyBottom;
  final double defenseLine;

  final double minEnemyBarWidth;
  final double maxEnemyBarWidth;
  final double maxEnemyBarHeight;
  final double minHudRedRatio;
  final double minHudBlueRatio;
}

class EnemyDetection {
  const EnemyDetection({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.distanceToCastle,
    required this.confidence,
  });

  /// Normalized center coordinates in the original screenshot.
  final double x;
  final double y;
  final double width;
  final double height;
  final double distanceToCastle;
  final double confidence;

  EnemySnapshot toEnemySnapshot(int index) => EnemySnapshot(
        id: 'enemy_$index',
        distanceToCastle: distanceToCastle,
        // A red health bar indicates a visible target, not its exact HP.
        healthRatio: 1,
        isBoss: false,
      );

  Map<String, Object?> toJson() => {
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'distanceToCastle': distanceToCastle,
        'confidence': confidence,
      };
}

class WildCastleVisionReport {
  const WildCastleVisionReport({
    required this.imageWidth,
    required this.imageHeight,
    required this.isLikelyGameScreen,
    required this.hudConfidence,
    required this.hpHudRedRatio,
    required this.mpHudBlueRatio,
    required this.enemies,
  });

  final int imageWidth;
  final int imageHeight;
  final bool isLikelyGameScreen;
  final double hudConfidence;
  final double hpHudRedRatio;
  final double mpHudBlueRatio;
  final List<EnemyDetection> enemies;

  bool get battleLikely => isLikelyGameScreen && enemies.isNotEmpty;
  int get visibleEnemyCount => enemies.length;

  /// Creates an observation without inventing information the current
  /// color-based detector cannot read. Castle HP, mana amount, wave and
  /// skill cooldowns remain unknown until dedicated detectors are validated.
  GameObservation toObservation({
    int wave = 0,
    Set<String> readySkillIds = const <String>{},
  }) {
    final safeEnemies = isLikelyGameScreen
        ? enemies.asMap().entries
            .map((entry) => entry.value.toEnemySnapshot(entry.key))
            .toList()
        : <EnemySnapshot>[];

    return GameObservation(
      wave: wave,
      enemies: safeEnemies,
      castleHpRatio: 0,
      castleHpKnown: false,
      manaRatio: 0,
      manaKnown: false,
      readySkillIds: readySkillIds,
    );
  }

  Map<String, Object?> toJson() => {
        'imageWidth': imageWidth,
        'imageHeight': imageHeight,
        'isLikelyGameScreen': isLikelyGameScreen,
        'hudConfidence': hudConfidence,
        'hpHudRedRatio': hpHudRedRatio,
        'mpHudBlueRatio': mpHudBlueRatio,
        'enemies': enemies.map((enemy) => enemy.toJson()).toList(),
      };
}

/// Lightweight offline image analysis: HUD color checks plus connected
/// components for thin red enemy health bars. It does not use a neural model.
class WildCastleVision {
  WildCastleVision({
    this.config = const WildCastleVisionConfig(),
  });

  final WildCastleVisionConfig config;

  WildCastleVisionReport analyze(Uint8List imageBytes) {
    if (imageBytes.isEmpty) {
      throw const FormatException('Screenshot bytes are empty.');
    }
    if (imageBytes.length > config.maxInputBytes) {
      throw const FormatException('Screenshot exceeds the configured byte limit.');
    }

    final decoded = img.decodeImage(imageBytes, frame: 0);
    if (decoded == null) {
      throw const FormatException('Unsupported or invalid screenshot format.');
    }
    if (decoded.width <= 0 ||
        decoded.height <= 0 ||
        decoded.width * decoded.height > config.maxInputPixels) {
      throw const FormatException('Screenshot dimensions exceed the safe limit.');
    }

    final originalWidth = decoded.width;
    final originalHeight = decoded.height;
    final frame = originalWidth > config.analysisWidth
        ? img.copyResize(
            decoded,
            width: config.analysisWidth,
            interpolation: img.Interpolation.nearest,
          )
        : decoded;

    final hud = _inspectHud(frame);
    final rawBars = _findRedHealthBars(frame);
    final scaleX = frame.width / originalWidth;
    final scaleY = frame.height / originalHeight;

    final detections = rawBars.map((bar) {
      final centerY = (bar.top + bar.bottom) / 2 / frame.height;
      final x = (bar.left + bar.right) / 2 / frame.width;
      final yDistance = (config.defenseLine - centerY) /
          (config.defenseLine - config.enemyTop);
      final distance = yDistance.clamp(0.0, 1.0).toDouble();

      final widthRatio = bar.width / frame.width;
      final heightRatio = bar.height / frame.height;
      final shapeScore = (bar.width / (bar.height * 4.0))
          .clamp(0.0, 1.0)
          .toDouble();
      final sizeScore = (widthRatio / 0.07).clamp(0.0, 1.0).toDouble();
      final confidence =
          (0.45 + 0.30 * shapeScore + 0.25 * sizeScore)
              .clamp(0.0, 0.98)
              .toDouble();

      return EnemyDetection(
        x: x,
        y: centerY,
        width: widthRatio,
        height: heightRatio,
        distanceToCastle: distance,
        confidence: confidence,
      );
    }).toList()
      ..sort((a, b) => a.y.compareTo(b.y));

    final likelyGame = hud.redRatio >= config.minHudRedRatio &&
        hud.blueRatio >= config.minHudBlueRatio;

    return WildCastleVisionReport(
      imageWidth: originalWidth,
      imageHeight: originalHeight,
      isLikelyGameScreen: likelyGame,
      hudConfidence: hud.confidence,
      hpHudRedRatio: hud.redRatio,
      mpHudBlueRatio: hud.blueRatio,
      enemies: likelyGame ? detections : const <EnemyDetection>[],
    );
  }

  _HudMetrics _inspectHud(img.Image frame) {
    final y1 = _fraction(config.hudTop, frame.height);
    final y2 = _fraction(config.hudBottom, frame.height);
    final hpX1 = _fraction(config.hpLeft, frame.width);
    final hpX2 = _fraction(config.hpRight, frame.width);
    final mpX1 = _fraction(config.mpLeft, frame.width);
    final mpX2 = _fraction(config.mpRight, frame.width);

    final redRatio = _colorRatio(
      frame,
      x1: hpX1,
      y1: y1,
      x2: hpX2,
      y2: y2,
      matches: _isHudRed,
    );
    final blueRatio = _colorRatio(
      frame,
      x1: mpX1,
      y1: y1,
      x2: mpX2,
      y2: y2,
      matches: _isHudBlue,
    );

    final confidence = ((redRatio / 0.20) + (blueRatio / 0.50)) / 2;
    return _HudMetrics(
      redRatio: redRatio,
      blueRatio: blueRatio,
      confidence: confidence.clamp(0.0, 1.0).toDouble(),
    );
  }

  double _colorRatio(
    img.Image frame, {
    required int x1,
    required int y1,
    required int x2,
    required int y2,
    required bool Function(double r, double g, double b) matches,
  }) {
    var matchesCount = 0;
    var pixels = 0;
    for (var y = y1; y < y2; y++) {
      for (var x = x1; x < x2; x++) {
        final pixel = frame.getPixel(x, y);
        if (matches(
          pixel.r.toDouble(),
          pixel.g.toDouble(),
          pixel.b.toDouble(),
        )) {
          matchesCount++;
        }
        pixels++;
      }
    }
    return pixels == 0 ? 0 : matchesCount / pixels;
  }

  List<_BarComponent> _findRedHealthBars(img.Image frame) {
    final width = frame.width;
    final height = frame.height;
    final top = _fraction(config.enemyTop, height);
    final bottom = _fraction(config.enemyBottom, height);
    final mask = Uint8List(width * height);
    final visited = Uint8List(width * height);

    for (var y = top; y < bottom; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = frame.getPixel(x, y);
        if (_isEnemyBarRed(
          pixel.r.toDouble(),
          pixel.g.toDouble(),
          pixel.b.toDouble(),
        )) {
          mask[y * width + x] = 1;
        }
      }
    }

    final queue = Int32List(width * height);
    final components = <_BarComponent>[];
    final minWidth = (width * config.minEnemyBarWidth)
        .ceil()
        .clamp(5, width);
    final maxWidth = (width * config.maxEnemyBarWidth)
        .ceil()
        .clamp(minWidth, width);
    final maxHeight = (height * config.maxEnemyBarHeight)
        .ceil()
        .clamp(3, height);

    for (var y = top; y < bottom; y++) {
      for (var x = 0; x < width; x++) {
        final seed = y * width + x;
        if (mask[seed] == 0 || visited[seed] != 0) continue;

        var head = 0;
        var tail = 0;
        queue[tail++] = seed;
        visited[seed] = 1;
        var left = x;
        var right = x;
        var componentTop = y;
        var componentBottom = y;
        var area = 0;

        while (head < tail) {
          final index = queue[head++];
          final px = index % width;
          final py = index ~/ width;
          area++;
          if (px < left) left = px;
          if (px > right) right = px;
          if (py < componentTop) componentTop = py;
          if (py > componentBottom) componentBottom = py;

          _enqueue(index - 1, px > 0, mask, visited, queue, tail);
          if (px > 0 && mask[index - 1] != 0 && visited[index - 1] == 1) {
            // tail is updated by the helper's mutable queue state below.
          }
          if (px + 1 < width) {
            final next = index + 1;
            if (mask[next] != 0 && visited[next] == 0) {
              visited[next] = 1;
              queue[tail++] = next;
            }
          }
          if (py > top) {
            final next = index - width;
            if (mask[next] != 0 && visited[next] == 0) {
              visited[next] = 1;
              queue[tail++] = next;
            }
          }
          if (py + 1 < bottom) {
            final next = index + width;
            if (mask[next] != 0 && visited[next] == 0) {
              visited[next] = 1;
              queue[tail++] = next;
            }
          }
        }

        final boxWidth = right - left + 1;
        final boxHeight = componentBottom - componentTop + 1;
        final centerX = (left + right) / 2 / width;
        if (boxWidth < minWidth ||
            boxWidth > maxWidth ||
            boxHeight > maxHeight ||
            boxWidth < boxHeight * 2.0 ||
            centerX < 0.025 ||
            centerX > 0.975 ||
            area < boxWidth * 0.30) {
          continue;
        }

        components.add(
          _BarComponent(
            left: left,
            right: right,
            top: componentTop,
            bottom: componentBottom,
          ),
        );
      }
    }

    return _mergeNearbyFragments(components, width, height);
  }

  List<_BarComponent> _mergeNearbyFragments(
    List<_BarComponent> input,
    int width,
    int height,
  ) {
    input.sort((a, b) {
      final byY = a.centerY.compareTo(b.centerY);
      return byY != 0 ? byY : a.left.compareTo(b.left);
    });

    final merged = <_BarComponent>[];
    for (final item in input) {
      var mergedIntoExisting = false;
      for (var i = 0; i < merged.length; i++) {
        final existing = merged[i];
        final closeX = (existing.centerX - item.centerX).abs() <
            width * 0.025;
        final closeY = (existing.centerY - item.centerY).abs() <
            height * 0.010;
        if (closeX && closeY) {
          merged[i] = existing.union(item);
          mergedIntoExisting = true;
          break;
        }
      }
      if (!mergedIntoExisting) merged.add(item);
    }
    return merged;
  }
}

bool _isHudRed(double r, double g, double b) =>
    r > 100 && r > g * 1.30 && r > b * 1.18 && g < 175;

bool _isHudBlue(double r, double g, double b) =>
    b > 95 && g > 75 && b > r * 1.08;

bool _isEnemyBarRed(double r, double g, double b) =>
    r > 110 && r > g * 1.50 && r > b * 1.25 && g < 150 && b < 150;

int _fraction(double value, int dimension) =>
    (value * dimension).round().clamp(0, dimension);

void _enqueue(
  int index,
  bool inBounds,
  Uint8List mask,
  Uint8List visited,
  Int32List queue,
  int tail,
) {
  if (!inBounds || mask[index] == 0 || visited[index] != 0) return;
  visited[index] = 1;
  queue[tail] = index;
}

class _HudMetrics {
  const _HudMetrics({
    required this.redRatio,
    required this.blueRatio,
    required this.confidence,
  });

  final double redRatio;
  final double blueRatio;
  final double confidence;
}

class _BarComponent {
  const _BarComponent({
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
  });

  final int left;
  final int right;
  final int top;
  final int bottom;

  int get width => right - left + 1;
  int get height => bottom - top + 1;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  _BarComponent union(_BarComponent other) => _BarComponent(
        left: left < other.left ? left : other.left,
        right: right > other.right ? right : other.right,
        top: top < other.top ? top : other.top,
        bottom: bottom > other.bottom ? bottom : other.bottom,
      );
}
