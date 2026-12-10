# Wild AI Engine

A small, offline-first decision and visual-observation engine for **Wild Castle TD**.

> This repository contains the engine only. It does not contain an Android app, screen-capture service, accessibility controller, or touch automation.

## Current modules

- **Vision:** decodes screenshot bytes and analyzes a normalized portrait HUD region.
- **Enemy detection:** finds candidate red horizontal health bars using color segmentation and connected components.
- **Brain bridge:** passes the visual observation into the decision engine and returns an action ID.
- **Decision learner:** tabular Q-learning with conservative initial preferences for configured area/boss skills.
- **Rewards:** positive and negative feedback based on measured battle events.
- **Persistence:** saves learned weights and bounded experience history.

## Important accuracy boundaries

The current screenshot detector is a lightweight computer-vision baseline, not a trained Wild Castle neural model.

It currently attempts to:
- verify the red/blue top HUD color pattern,
- detect thin red health-bar candidates in the central lane,
- estimate approximate enemy distance from vertical position,
- pass those candidates into the Q-learning state.

It does **not yet** reliably identify enemy species, heroes, bosses, exact HP/mana numbers, wave number, skill icons, skill cooldown/readiness, victory or defeat overlays, or exact damage. It deliberately marks castle HP and mana as unknown rather than treating the player HP display as castle health. The engine does not invent those values.

The detector is calibrated against the portrait screenshots supplied during development. Different game resolutions, screen scaling, themes, or battle layouts may require adjusting `WildCastleVisionConfig`. Candidate red bars are detections, not guaranteed enemy identities; real gameplay screenshots are needed to measure precision and recall.

## Vision-to-brain flow

```dart
final brain = WildCastleBrain();
final result = brain.decideFromScreenshot(
  screenshotBytes,
  availableActions: const [
    CandidateAction(id: 'wait', kind: ActionKind.wait),
    CandidateAction(
      id: 'skill_lightning',
      kind: ActionKind.useSkill,
      skillId: 'lightning',
      tags: {'area'},
    ),
  ],
  // Only include skills confirmed ready by a validated game adapter.
  readySkillIds: const {'lightning'},
  skillReadinessKnown: true,
  explore: false,
);

print(result.vision.visibleEnemyCount);
print(result.observation.stateKey);
print(result.action.id);
```

For skill actions, the caller must supply the candidate action and its ID in `readySkillIds`, then set `skillReadinessKnown: true` after a validated cooldown/readiness check. The current screenshot vision does not infer skill readiness, so unknown skills are filtered out and the brain falls back to waiting. It also waits when no enemy-bar candidate is visible.

To learn and save after a measured transition, call `learnFromScreenshotTransition` with before/after screenshots and verified feedback from the game adapter. Rewards should not be assigned to a decision unless the game result can reasonably be attributed to it.

## Persistence

- `wild_ai_weights.json`: learned Q-values and exploration setting.
- `wild_ai_memory.json`: bounded recent transitions and counters.

The caller supplies the application storage directory. Screenshots are analyzed in memory and are not kept in the experience log.

## External model research

`assets/model_catalog.json` documents a small optional EfficientDet-Lite0 INT8 model (~4.6 MB, Apache-2.0). That model is trained for generic COCO categories, not Wild Castle characters or UI. It is not downloaded, bundled, or enabled. A game-specific model requires a labeled screenshot dataset and validation first.

## Tests

Dart SDK 3.3 or newer:

```sh
dart pub get
dart format .
dart analyze
dart test
dart run example/simulate.dart
```

GitHub Actions runs format, analyze, and tests on each push.

## Roadmap

1. Collect separate, real battle screenshots from multiple waves and layouts.
2. Label enemy health bars, defenders, skill slots/readiness, boss markers, and outcomes.
3. Calibrate and test detection accuracy against those screenshots.
4. Add more visual signals only when they can be validated.
5. Connect the tested engine to the separate controller project.

Current status: **visual baseline plus decision bridge; not yet validated for autonomous live gameplay.**
