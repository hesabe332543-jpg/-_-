# Wild AI Engine

A small, standalone decision and learning engine for **Wild Castle TD**.

> This repository contains the engine only. It does not contain an Android app, screen-capture service, accessibility controller, or game automation code.

## First version

- Pure Dart core with no runtime package dependencies.
- Converts structured battle observations into compact state keys.
- Chooses among actions supplied by a future game adapter.
- Learns from measured battle outcomes with tabular Q-learning.
- Stores learned Q-values separately from the experience log.
- Saves and restores both files so learning survives restarts.
- Includes a reward calculator, tests, and a small simulation example.

## Important boundary

The engine currently receives **structured observations** (enemy count, enemy distance, castle health, mana, available skills). It does not yet recognize these details directly from screenshots. A separate vision adapter must supply them. This separation keeps the decision engine small and lets us later connect a game-specific vision system without rewriting the learner.

The action adapter must also provide valid action IDs and perform the chosen action. This repository only chooses and learns; it does not tap the phone.

## Files written by the engine

- `wild_ai_weights.json`: learned Q-values and exploration setting.
- `wild_ai_memory.json`: compact transition history and counters.

The memory history is bounded to avoid unending storage growth. Screenshots are not stored by the core.

## Learning

The first learner uses tabular Q-learning. It updates a state/action value using the measured reward and the best available value in the next state. Initial action preferences are small hand-written safety priors, not pretrained neural-network weights. They are only a starting point; experience gradually changes the Q-values.

Reward inputs should come from observed results (kills, damage, castle-health loss, skill hits/misses, wave completion, victory or defeat). Do not penalize an action for a loss unless the adapter can reasonably attribute that loss to the action.

## External model research

An optional model catalog is kept in `assets/model_catalog.json`. The listed EfficientDet-Lite0 INT8 model is about 4.6 MB and Apache-2.0 licensed, but it was trained on COCO's general object categories, not Wild Castle characters or UI. It is **not bundled or enabled**. A game-specific detector should be trained or adapted from labeled Wild Castle screenshots before we rely on it.

## Run tests

Install Dart SDK 3.3 or newer, then:

```sh
dart pub get
dart test
dart run example/simulate.dart
```

## Roadmap

1. Validate the state/reward/learning loop with simulations.
2. Add a game-specific screenshot-to-observation vision adapter.
3. Collect small, labeled battle samples and verify detections.
4. Connect the engine to the existing controller only after the engine is tested.

Current status: **foundation only; not yet tested on a live Wild Castle battle.**
