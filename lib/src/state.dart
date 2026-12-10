enum ActionKind { wait, useSkill, other }

class EnemySnapshot {
  const EnemySnapshot({
    required this.id,
    required this.distanceToCastle,
    this.healthRatio = 1.0,
    this.isBoss = false,
  });

  final String id;

  /// 0 means at the castle; 1 means far away.
  final double distanceToCastle;
  final double healthRatio;
  final bool isBoss;

  Map<String, Object?> toJson() => {
        'id': id,
        'distanceToCastle': distanceToCastle,
        'healthRatio': healthRatio,
        'isBoss': isBoss,
      };

  factory EnemySnapshot.fromJson(Map<String, Object?> json) {
    return EnemySnapshot(
      id: json['id'] as String? ?? 'unknown',
      distanceToCastle: _unit(json['distanceToCastle']),
      healthRatio: _unit(json['healthRatio']),
      isBoss: json['isBoss'] as bool? ?? false,
    );
  }
}

class GameObservation {
  const GameObservation({
    required this.wave,
    required this.enemies,
    required this.castleHpRatio,
    required this.manaRatio,
    this.enemyCountKnown = true,
    this.waveKnown = true,
    this.castleHpKnown = true,
    this.manaKnown = true,
    this.skillReadinessKnown = true,
    this.readySkillIds = const <String>{},
  });

  final int wave;
  final List<EnemySnapshot> enemies;
  final double castleHpRatio;
  final double manaRatio;
  final bool enemyCountKnown;
  final bool waveKnown;
  final bool castleHpKnown;
  final bool manaKnown;
  final bool skillReadinessKnown;
  final Set<String> readySkillIds;

  bool get hasUrgentEnemy =>
      enemies.any((enemy) => enemy.distanceToCastle <= 0.18);

  bool get hasBoss => enemies.any((enemy) => enemy.isBoss);

  /// A compact, repeatable state representation for the Q-table.
  String get stateKey {
    final count = enemies.length;
    final enemyBand = !enemyCountKnown
        ? 'unknown'
        : count == 0
            ? 'none'
            : count < 3
                ? 'few'
                : count < 6
                    ? 'group'
                    : 'crowd';

    final castleBand = !castleHpKnown
        ? 'unknown'
        : castleHpRatio < 0.25
            ? 'critical'
            : castleHpRatio < 0.60
                ? 'low'
                : 'healthy';

    final manaBand = !manaKnown
        ? 'unknown'
        : manaRatio < 0.15
            ? 'empty'
            : manaRatio < 0.55
                ? 'medium'
                : 'high';

    final skillBand = !skillReadinessKnown
        ? 'unknown'
        : readySkillIds.isEmpty
            ? 'zero'
            : readySkillIds.length == 1
                ? 'one'
                : 'many';

    final waveBand = !waveKnown
        ? 'unknown'
        : wave < 5
            ? 'early'
            : wave < 20
                ? 'mid'
                : 'late';

    final urgentBand = !enemyCountKnown
        ? 'unknown'
        : hasUrgentEnemy
            ? 'urgent'
            : 'not_urgent';
    final bossBand = !enemyCountKnown
        ? 'unknown'
        : hasBoss
            ? 'boss'
            : 'no_boss';

    return [
      waveBand,
      enemyBand,
      urgentBand,
      bossBand,
      castleBand,
      manaBand,
      skillBand,
    ].join('|');
  }

  Map<String, Object?> toJson() => {
        'wave': wave,
        'enemies': enemies.map((enemy) => enemy.toJson()).toList(),
        'castleHpRatio': castleHpRatio,
        'manaRatio': manaRatio,
        'enemyCountKnown': enemyCountKnown,
        'waveKnown': waveKnown,
        'castleHpKnown': castleHpKnown,
        'manaKnown': manaKnown,
        'skillReadinessKnown': skillReadinessKnown,
        'readySkillIds': readySkillIds.toList()..sort(),
      };

  factory GameObservation.fromJson(Map<String, Object?> json) {
    final rawEnemies = json['enemies'] as List? ?? const [];
    final rawSkills = json['readySkillIds'] as List? ?? const [];
    return GameObservation(
      wave: (json['wave'] as num?)?.toInt() ?? 0,
      enemies: rawEnemies
          .whereType<Map>()
          .map((item) => EnemySnapshot.fromJson(
                Map<String, Object?>.from(item),
              ))
          .toList(),
      castleHpRatio: _unit(json['castleHpRatio']),
      manaRatio: _unit(json['manaRatio']),
      enemyCountKnown: json['enemyCountKnown'] as bool? ?? true,
      waveKnown: json['waveKnown'] as bool? ?? true,
      castleHpKnown: json['castleHpKnown'] as bool? ?? true,
      manaKnown: json['manaKnown'] as bool? ?? true,
      skillReadinessKnown: json['skillReadinessKnown'] as bool? ?? true,
      readySkillIds: rawSkills.whereType<String>().toSet(),
    );
  }
}

class CandidateAction {
  const CandidateAction({
    required this.id,
    required this.kind,
    this.skillId,
    this.tags = const <String>{},
  });

  /// Stable action identifier, e.g. "wait" or "skill_lightning".
  final String id;
  final ActionKind kind;
  final String? skillId;

  /// Optional labels such as "area" or "boss" supplied by the game adapter.
  final Set<String> tags;

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'skillId': skillId,
        'tags': tags.toList()..sort(),
      };
}

double _unit(Object? value) {
  final number = value is num ? value.toDouble() : 0.0;
  return number.clamp(0.0, 1.0).toDouble();
}
