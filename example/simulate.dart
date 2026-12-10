import 'package:wild_ai_engine/wild_ai_engine.dart';

Future<void> main() async {
  final engine = WildAiEngine();
  const wait = CandidateAction(id: 'wait', kind: ActionKind.wait);
  const lightning = CandidateAction(
    id: 'skill_lightning',
    kind: ActionKind.useSkill,
    skillId: 'lightning',
    tags: const {'area'},
  );

  final before = GameObservation(
    wave: 4,
    enemies: const [
      EnemySnapshot(id: 'e1', distanceToCastle: 0.45),
      EnemySnapshot(id: 'e2', distanceToCastle: 0.32),
      EnemySnapshot(id: 'e3', distanceToCastle: 0.12),
    ],
    castleHpRatio: 0.82,
    manaRatio: 0.70,
    readySkillIds: const {'lightning'},
  );

  final action = engine.chooseAction(before, const [wait, lightning]);
  print('Chosen action: ' + action.id);

  final after = GameObservation(
    wave: 4,
    enemies: const [
      EnemySnapshot(id: 'e2', distanceToCastle: 0.28),
    ],
    castleHpRatio: 0.82,
    manaRatio: 0.40,
  );

  final reward = engine.learnFromStep(
    before: before,
    action: action,
    feedback: BattleFeedback(
      enemyKills: 2,
      skillHitCount: action.id == 'skill_lightning' ? 1 : 0,
    ),
    after: after,
    nextActions: const [wait],
    terminal: false,
  );

  print('Reward: ' + reward.value.toStringAsFixed(1));
  print('Reason(s): ' + reward.reasons.join(', '));
  await engine.saveToDirectory('training_data');
  print('Saved weights and memory to training_data/.');
}
