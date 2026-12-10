class BattleFeedback {
  const BattleFeedback({
    this.enemyKills = 0,
    this.damageDealtRatio = 0,
    this.castleHpLostRatio = 0,
    this.skillHitCount = 0,
    this.skillMissCount = 0,
    this.completedWave = false,
    this.victory = false,
    this.defeat = false,
  });

  final int enemyKills;

  /// Damage dealt as a fraction of a reference enemy health bar (0 to 1).
  final double damageDealtRatio;

  /// Fraction of castle HP lost during this step (0 to 1).
  final double castleHpLostRatio;
  final int skillHitCount;
  final int skillMissCount;
  final bool completedWave;
  final bool victory;
  final bool defeat;
}

class RewardResult {
  const RewardResult({
    required this.value,
    required this.reasons,
  });

  final double value;
  final List<String> reasons;
}

class RewardCalculator {
  const RewardCalculator();

  RewardResult calculate(BattleFeedback feedback) {
    var reward = 0.0;
    final reasons = <String>[];

    if (feedback.enemyKills > 0) {
      final points = feedback.enemyKills * 3.0;
      reward += points;
      reasons.add('enemy_kills:+' + points.toStringAsFixed(1));
    }

    final damage = feedback.damageDealtRatio.clamp(0.0, 1.0) * 4.0;
    if (damage > 0) {
      reward += damage;
      reasons.add('damage_dealt:+' + damage.toStringAsFixed(1));
    }

    final castleLoss =
        feedback.castleHpLostRatio.clamp(0.0, 1.0) * 50.0;
    if (castleLoss > 0) {
      reward -= castleLoss;
      reasons.add('castle_hp_lost:-' + castleLoss.toStringAsFixed(1));
    }

    if (feedback.skillHitCount > 0) {
      final points = feedback.skillHitCount * 2.0;
      reward += points;
      reasons.add('skill_hits:+' + points.toStringAsFixed(1));
    }

    if (feedback.skillMissCount > 0) {
      final points = feedback.skillMissCount * 5.0;
      reward -= points;
      reasons.add('skill_misses:-' + points.toStringAsFixed(1));
    }

    if (feedback.completedWave) {
      reward += 15;
      reasons.add('wave_complete:+15');
    }

    if (feedback.victory) {
      reward += 100;
      reasons.add('victory:+100');
    }

    if (feedback.defeat) {
      reward -= 60;
      reasons.add('defeat:-60');
    }

    final bounded = reward.clamp(-100.0, 150.0).toDouble();
    if (reasons.isEmpty) reasons.add('no_measured_change:0');
    return RewardResult(value: bounded, reasons: reasons);
  }
}
