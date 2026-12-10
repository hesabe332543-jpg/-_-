import 'dart:io';

import 'package:test/test.dart';
import 'package:wild_ai_engine/wild_ai_engine.dart';

void main() {
  group('Wild AI engine', () {
    test('state key changes when the battle becomes urgent', () {
      final calm = GameObservation(
        wave: 2,
        enemies: const [
          EnemySnapshot(id: 'e1', distanceToCastle: 0.8),
        ],
        castleHpRatio: 1,
        manaRatio: 0.8,
      );
      final urgent = GameObservation(
        wave: 2,
        enemies: const [
          EnemySnapshot(id: 'e1', distanceToCastle: 0.1),
        ],
        castleHpRatio: 1,
        manaRatio: 0.8,
      );

      expect(calm.stateKey, isNot(urgent.stateKey));
    });

    test('reward increases for measured success and falls for castle damage', () {
      const calculator = RewardCalculator();
      final good = calculator.calculate(
        const BattleFeedback(enemyKills: 2, skillHitCount: 1),
      );
      final bad = calculator.calculate(
        const BattleFeedback(castleHpLostRatio: 0.5),
      );

      expect(good.value, greaterThan(0));
      expect(bad.value, lessThan(0));
    });

    test('area skill receives a starting preference against a group', () {
      final observation = GameObservation(
        wave: 3,
        enemies: const [
          EnemySnapshot(id: 'a', distanceToCastle: 0.6),
          EnemySnapshot(id: 'b', distanceToCastle: 0.5),
          EnemySnapshot(id: 'c', distanceToCastle: 0.4),
        ],
        castleHpRatio: 1,
        manaRatio: 0.8,
        readySkillIds: const {'area_skill'},
      );
      final agent = QLearningAgent(randomSeed: 4);
      const wait = CandidateAction(id: 'wait', kind: ActionKind.wait);
      const area = CandidateAction(
        id: 'area',
        kind: ActionKind.useSkill,
        skillId: 'area_skill',
        tags: {'area'},
      );

      final choice = agent.chooseAction(
        observation,
        const [wait, area],
        explore: false,
      );
      expect(choice.id, 'area');
    });

    test('q-learning updates a state/action value', () {
      final agent = QLearningAgent(randomSeed: 7);
      final updated = agent.learn(
        stateKey: 'state_a',
        actionId: 'skill_1',
        reward: 10,
        nextStateKey: 'state_b',
        nextActionIds: const [],
        terminal: true,
      );

      expect(updated, closeTo(1.5, 0.0001));
      expect(agent.valueFor('state_a', 'skill_1'), closeTo(1.5, 0.0001));
    });

    test('learning step can save and restore weights and memory', () async {
      final directory =
          await Directory.systemTemp.createTemp('wild-ai-engine-');
      try {
        final engine = WildAiEngine(
          agent: QLearningAgent(randomSeed: 2),
        );
        final observation = GameObservation(
          wave: 1,
          enemies: const [],
          castleHpRatio: 1,
          manaRatio: 1,
        );
        const wait = CandidateAction(id: 'wait', kind: ActionKind.wait);

        await engine.learnAndSaveFromStep(
          directoryPath: directory.path,
          before: observation,
          action: wait,
          feedback: const BattleFeedback(enemyKills: 1),
          after: observation,
          nextActions: const [wait],
          terminal: true,
        );

        final restored = await WildAiEngine.loadFromDirectory(
          directory.path,
          randomSeed: 2,
        );
        expect(restored.memory.totalTransitions, 1);
        expect(
          restored.agent.valueFor(observation.stateKey, 'wait'),
          greaterThan(0),
        );
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('weights can be serialized and restored', () {
      final agent = QLearningAgent(randomSeed: 1);
      agent.learn(
        stateKey: 's',
        actionId: 'a',
        reward: 5,
        nextStateKey: 'n',
        nextActionIds: const [],
        terminal: true,
      );

      final restored = QLearningAgent.fromJson(agent.toJson(), randomSeed: 1);
      expect(restored.valueFor('s', 'a'), closeTo(0.75, 0.0001));
    });
  });
}
