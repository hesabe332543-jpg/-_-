import 'dart:io';

import 'agent.dart';
import 'memory.dart';
import 'reward.dart';
import 'state.dart';

class WildAiEngine {
  WildAiEngine({
    QLearningAgent? agent,
    ExperienceMemory? memory,
  })  : agent = agent ?? QLearningAgent(),
        memory = memory ?? ExperienceMemory();

  final QLearningAgent agent;
  final ExperienceMemory memory;
  final RewardCalculator _rewardCalculator = const RewardCalculator();
  final JsonFileStore _fileStore = JsonFileStore();

  CandidateAction chooseAction(
    GameObservation observation,
    List<CandidateAction> candidates, {
    bool explore = true,
  }) {
    return agent.chooseAction(
      observation,
      candidates,
      explore: explore,
    );
  }

  RewardResult learnFromStep({
    required GameObservation before,
    required CandidateAction action,
    required BattleFeedback feedback,
    required GameObservation after,
    required List<CandidateAction> nextActions,
    required bool terminal,
  }) {
    final result = _rewardCalculator.calculate(feedback);

    agent.learn(
      stateKey: before.stateKey,
      actionId: action.id,
      reward: result.value,
      nextStateKey: after.stateKey,
      nextActionIds: nextActions.map((item) => item.id).toList(),
      terminal: terminal,
    );

    memory.add(
      ExperienceRecord(
        stateKey: before.stateKey,
        actionId: action.id,
        reward: result.value,
        nextStateKey: after.stateKey,
        terminal: terminal,
        reasons: result.reasons,
        timestamp: DateTime.now().toUtc().toIso8601String(),
      ),
      victory: feedback.victory,
      defeat: feedback.defeat,
    );

    return result;
  }

  /// Learns from one step and persists both files immediately.
  Future<RewardResult> learnAndSaveFromStep({
    required String directoryPath,
    required GameObservation before,
    required CandidateAction action,
    required BattleFeedback feedback,
    required GameObservation after,
    required List<CandidateAction> nextActions,
    required bool terminal,
  }) async {
    final result = learnFromStep(
      before: before,
      action: action,
      feedback: feedback,
      after: after,
      nextActions: nextActions,
      terminal: terminal,
    );
    await saveToDirectory(directoryPath);
    return result;
  }

  Future<void> saveToDirectory(String directoryPath) async {
    final directory = Directory(directoryPath);
    await directory.create(recursive: true);
    await _fileStore.saveJson(
      File(directoryPath + Platform.pathSeparator + 'wild_ai_weights.json'),
      agent.toJson(),
    );
    await _fileStore.saveJson(
      File(directoryPath + Platform.pathSeparator + 'wild_ai_memory.json'),
      memory.toJson(),
    );
  }

  static Future<WildAiEngine> loadFromDirectory(
    String directoryPath, {
    int? randomSeed,
  }) async {
    final store = JsonFileStore();
    final weightsFile =
        File(directoryPath + Platform.pathSeparator + 'wild_ai_weights.json');
    final memoryFile =
        File(directoryPath + Platform.pathSeparator + 'wild_ai_memory.json');

    final weights = await store.loadJson(weightsFile);
    final memoryJson = await store.loadJson(memoryFile);

    return WildAiEngine(
      agent: weights.isEmpty
          ? QLearningAgent(randomSeed: randomSeed)
          : QLearningAgent.fromJson(weights, randomSeed: randomSeed),
      memory: memoryJson.isEmpty
          ? ExperienceMemory()
          : ExperienceMemory.fromJson(memoryJson),
    );
  }
}
