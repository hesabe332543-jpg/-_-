# Image dataset review — 2026-12-10

## Current inventory
- 60 image files are present in `training_data/images/`.
- Their combined size was previously verified as approximately 10.7 MB.
- Manifest entries are marked `unlabeled`; no object boxes or semantic labels exist yet.

## Initial visual spot-check
A sample of 18 files was inspected directly from the repository. The sample contains:
- Wild Castle promotional artwork, character art, and castle/turret marketing images.
- Images that clearly belong to unrelated games/apps (examples included Grim Arcade, Loop and Loot, Merge War, Kitty Castle) and unrelated generic images.
- The reviewed Wild Castle images are promotional/character artwork, not clean in-battle screenshots with the live HUD and enemy health bars needed to calibrate the current detector.

This is a spot-check, not a full 60-image audit. Do not assume the remaining files are valid.

## Decision
- Keep the existing files as a raw collection; do not delete them automatically.
- Do not use this collection to train a Wild Castle detector yet.
- Do not treat promotional art as gameplay evidence.
- The broad page scraper is paused by default because it harvested unrelated assets.
- Future accepted samples must be verified as actual Wild Castle battle/gameplay screens, then annotated for enemy bars, units, HUD, skill slots, and outcomes.

## Next safe steps
1. Build a source filter that extracts only the target game's own screenshot gallery, not every image URL on a store page.
2. Review each candidate before it enters the accepted dataset.
3. Keep rejected images in a separate raw/rejected area or exclude them from training.
4. Collect real gameplay screenshots across waves and layouts before calibrating or training the vision model.

No model training has been performed by this audit.
