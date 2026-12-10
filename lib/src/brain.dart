import 'dart:typed_data';

import 'engine.dart';
import 'reward.dart';
import 'state.dart';
import 'vision.dart';

class WildCastleScreenshotDecision {
  const WildCastleScreenshotDecision({
    required this.vision,
    required this.observation,
    required this.action,
  });

  final WildCastleVisionReport vision;
  final GameObservation observation;
  final CandidateAction action;
}

/// Connects screenshot analysis to the existing learner. It never taps or
/// controls Android; it only returns the action ID for a separate adapter.
class WildCastleBrain {
  WildCastleBrain({
    WildAiEngine? engine,
    WildCastleVision? vision,
  })  : engine = engine ?? WildAiEngine(),
        vision = vision ?? WildCastleVision();

  final WildAiEngine engine;
  final WildCastleVision vision;

  static const CandidateAction safeWaitAction =
      CandidateAction(id: 'wait', kind: ActionKind.wait);

  WildCastleScreenshotDecision decideFromScreenshot(
    Uint8List screenshotBytes, {
    List<CandidateAction> availableActions = const <CandidateAction>[],
    Set<String> readySkillIds = const <String>{},
    bool skillReadinessKnown = false,
    bool explore = true,
  }) {
    final report = vision.analyze(screenshotBytes);
    final observation = report.toObservation(
      readySkillIds: readySkillIds,
      skillReadinessKnown: skillReadinessKnown,
    );
    final candidates = availableActions
        .where((action) =>
            action.kind != ActionKind.useSkill ||
            (skillReadinessKnown &&
                action.skillId != null &&
                readySkillIds.contains(action.skillId)))
        .toList();

    final safeCandidates = candidates.isEmpty
        ? const <CandidateAction>[safeWaitAction]
        : candidates;

    // Only make a combat decision when an enemy health-bar candidate is
    // visible. Skill actions also require an explicit ready-skill signal.
    final action = report.battleLikely
        ? engine.chooseAction(
            observation,
            safeCandidates,
            explore: explore,
          )
        : safeWaitAction;

    return WildCastleScreenshotDecision(
      vision: report,
      observation: observation,
      action: action,
    );
  }

  Future<RewardResult> learnFromScreenshotTransition({
    required String saveDirectory,
    required Uint8List beforeScreenshot,
    required CandidateAction action,
    required BattleFeedback measuredFeedback,
    required Uint8List afterScreenshot,
    required List<CandidateAction> nextAvailableActions,
    required bool terminal,
    Set<String> beforeReadySkillIds = const <String>{},
    Set<String> afterReadySkillIds = const <String>{},
    bool skillReadinessKnown = false,
  }) async {
    final beforeReport = vision.analyze(beforeScreenshot);
    final afterReport = vision.analyze(afterScreenshot);
    if (!beforeReport.isLikelyGameScreen ||
        !afterReport.isLikelyGameScreen) {
      throw StateError(
        'Learning was not saved because one screenshot did not pass '
        'the Wild Castle HUD check.',
      );
    }

    return engine.learnAndSaveFromStep(
      directoryPath: saveDirectory,
      before: beforeReport.toObservation(
        readySkillIds: beforeReadySkillIds,
        skillReadinessKnown: skillReadinessKnown,
      ),
      action: action,
      feedback: measuredFeedback,
      after: afterReport.toObservation(
        readySkillIds: afterReadySkillIds,
        skillReadinessKnown: skillReadinessKnown,
      ),
      nextActions: nextAvailableActions,
      terminal: terminal,
    );
  }
}
