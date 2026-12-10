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

## Better source located
- The official Google Play listing exposes its own gallery with screenshot-labelled items ("Screenshot 1 of 35" through "Screenshot 35 of 35"). The same page also contains a "More by Funovus" section with other games, which explains why a scraper that collects every image URL can mix unrelated titles into this dataset.
- The collector was narrowed to image elements whose own alt text says "Screenshot", from the official Wild Castle listing only. Its first strict run found 14 screenshot-labelled URLs; all 14 were already present by hash in the existing raw collection, so it added 0 files.
- A useful visual reference for a real battle screen is the [Wild Castle gameplay screenshot in GamingonPhone's guide](https://gamingonphone.com/guides/wild-castle-tower-defense-td-beginners-guide-and-tips/). It shows a battle lane, enemy health bars, heroes, and the AUTO/speed controls. It is a reference lead, not yet copied into the repository or approved as training data.

The official listing can be checked here: https://play.google.com/store/apps/details?id=com.wildsky.wildcastle
