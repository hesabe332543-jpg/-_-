# Wild Castle image dataset review

## Existing cleanup
- 24 landscape image files remain in the review manifest.
- 36 rejected entries are retained as metadata/hashes in `rejected_images.jsonl`; rejected image bytes were removed.
- The remaining images are not yet approved training data. Their aspect ratio alone does not prove they are real gameplay.

## Collector v3: current and historical sources
The collector now checks game-specific listing pages from:
- Official Google Play listing (current screenshots).
- AppBrain's Wild Castle listing.
- APKMirror's Wild Castle version archive and discovered version-specific release pages.
- AppAgg's Wild Castle listing.
- MWM's Wild Castle listing.

It downloads only images from an explicit image-host allowlist and requires landscape screenshot-like dimensions (at least 480x260, aspect ratio 1.40-1.95). It validates image bytes, rejects duplicates by SHA-256, and records source/version-page provenance when available.

## Safety and bandwidth limits
- Manual workflow only; disabled by default.
- Maximum 20 new images per run, default 12.
- Maximum 2 MB per image.
- Maximum 10 HTML pages per run.
- APK files are never downloaded.
- New candidates go only to `training_data/needs_review/`.
- Nothing is automatically promoted to accepted training data.

## Important limitation
This is a conservative multi-source collector and geometry filter, not a trained visual classifier. Old listing pages may no longer be available, some pages may block automated access, and some promotional landscape images can still pass. A human must verify actual gameplay HUD, enemies, heroes/towers, and controls before training.
