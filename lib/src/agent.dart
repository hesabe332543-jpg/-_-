import 'dart:math';

import 'state.dart';

class QLearningConfig {
  const QLearningConfig({
    this.learningRate = 0.15,
    this.discountFactor = 0.90,
    this.initialEpsilon = 0.18,
    this.minimumEpsilon = 0.03,
    this.epsilonDecay = 0.999,
  });

  final double learningRate;
  final double discountFactor;
  final double initialEpsilon;
  final double minimumEpsilon;
  final double epsilonDecay;
}

class QLearningAgent {
  QLearningAgent({
    QLearningConfig config = const QLearningConfig(),
    int? randomSeed,
  })  : config = config,
        epsilon = config.initialEpsilon,
        qValues = <String, Map<String, double>>{},
        _random = Random(randomSeed);

  QLearningAgent._loaded({
    required this.config,
    required this.epsilon,
    required Map<String, Map<String, double>> qValues,
    int? randomSeed,
  })  : qValues = qValues,
        _random = Random(randomSeed);

  final QLearningConfig config;
  final Random _random;
  double epsilon;
  final Map<String, Map<String, double>> qValues;

  CandidateAction chooseAction(
    GameObservation observation,
    List<CandidateAction> candidates, {
    bool explore = true,
  }) {
    if (candidates.isEmpty) {
      throw ArgumentError('At least one candidate action is required.');
    }

    if (explore && _random.nextDouble() < epsilon) {
      return candidates[_random.nextInt(candidates.length)];
    }

    final state = observation.stateKey;
    var best = candidates.first;
    var bestScore = double.negativeInfinity;

    for (final action in candidates) {
      final learned = qValues[state]?[action.id] ?? 0.0;
      final score = learned + _startingPrior(observation, action);
      if (score > bestScore ||
          (score == bestScore && action.id.compareTo(best.id) < 0)) {
        best = action;
        bestScore = score;
      }
    }
    return best;
  }

  /// Updates Q(s,a) using a measured reward and the next available actions.
  double learn({
    required String stateKey,
    required String actionId,
    required double reward,
    required String nextStateKey,
    required List<String> nextActionIds,
    required bool terminal,
  }) {
    final stateValues =
        qValues.putIfAbsent(stateKey, () => <String, double>{});
    final oldValue = stateValues[actionId] ?? 0.0;

    var bestNextValue = 0.0;
    if (!terminal && nextActionIds.isNotEmpty) {
      final nextValues = qValues[nextStateKey] ?? const <String, double>{};
      for (final id in nextActionIds) {
        final value = nextValues[id] ?? 0.0;
        if (value > bestNextValue) bestNextValue = value;
      }
    }

    final target = reward +
        (terminal ? 0.0 : config.discountFactor * bestNextValue);
    final updated =
        oldValue + config.learningRate * (target - oldValue);
    stateValues[actionId] = updated;

    epsilon = max(
      config.minimumEpsilon,
      epsilon * config.epsilonDecay,
    );
    return updated;
  }

  double valueFor(String stateKey, String actionId) =>
      qValues[stateKey]?[actionId] ?? 0.0;

  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'epsilon': epsilon,
        'config': {
          'learningRate': config.learningRate,
          'discountFactor': config.discountFactor,
          'initialEpsilon': config.initialEpsilon,
          'minimumEpsilon': config.minimumEpsilon,
          'epsilonDecay': config.epsilonDecay,
        },
        'qValues': qValues.map(
          (state, values) => MapEntry(state, values),
        ),
      };

  factory QLearningAgent.fromJson(
    Map<String, Object?> json, {
    int? randomSeed,
  }) {
    final rawConfig = Map<String, Object?>.from(
      json['config'] as Map? ?? const {},
    );
    final config = QLearningConfig(
      learningRate: _number(rawConfig['learningRate'], 0.15),
      discountFactor: _number(rawConfig['discountFactor'], 0.90),
      initialEpsilon: _number(rawConfig['initialEpsilon'], 0.18),
      minimumEpsilon: _number(rawConfig['minimumEpsilon'], 0.03),
      epsilonDecay: _number(rawConfig['epsilonDecay'], 0.999),
    );

    final rawTable = json['qValues'] as Map? ?? const {};
    final table = <String, Map<String, double>>{};
    for (final entry in rawTable.entries) {
      final rawActions = entry.value as Map? ?? const {};
      table[entry.key.toString()] = {
        for (final action in rawActions.entries)
          action.key.toString(): _number(action.value, 0.0),
      };
    }

    final loadedEpsilon = _number(
      json['epsilon'],
      config.initialEpsilon,
    ).clamp(config.minimumEpsilon, 1.0).toDouble();

    return QLearningAgent._loaded(
      config: config,
      epsilon: loadedEpsilon,
      qValues: table,
      randomSeed: randomSeed,
    );
  }

  double _startingPrior(
    GameObservation observation,
    CandidateAction action,
  ) {
    if (action.kind == ActionKind.wait) {
      return observation.enemies.isEmpty ? 0.25 : 0.0;
    }

    if (action.kind == ActionKind.useSkill) {
      final ready = action.skillId != null &&
          observation.readySkillIds.contains(action.skillId);
      if (!ready || observation.enemies.isEmpty) return -0.75;

      var prior = observation.enemies.length >= 3 ? 0.30 : 0.05;
      if (observation.enemies.length >= 3 && action.tags.contains('area')) {
        prior += 0.35;
      }
      if (observation.hasBoss && action.tags.contains('boss')) {
        prior += 0.40;
      }
      if (observation.hasUrgentEnemy || observation.castleHpRatio < 0.35) {
        prior += 0.20;
      }
      return prior;
    }

    return 0.0;
  }
}

double _number(Object? value, double fallback) =>
    value is num ? value.toDouble() : fallback;
