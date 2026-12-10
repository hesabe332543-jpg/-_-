# Wild Castle image dataset review

## Cleanup performed
- Removed 36 files that were square/portrait assets or unusually wide banner-like images. Those shapes are not useful as full battle-screen captures for the current vision engine.
- Kept 24 landscape images with screenshot-like dimensions (mostly 16:9). They are **needs_review**, not accepted training data: dimensions alone cannot prove that an image is a real battle screen.
- Rejected-file metadata and SHA-256 hashes are retained in `rejected_images.jsonl`; image bytes were removed from the repository.
- The previous visual spot-check found promotional art and unrelated app/game assets. This was a sample review, not a complete semantic audit of every image.

## Improved collector
- Reads only image elements whose own alt text contains “Screenshot” on the official Wild Castle Google Play listing.
- Allows only the Google Play image CDN host.
- Rejects square/portrait images, banners, tiny images, oversized downloads, invalid image data, and duplicate hashes.
- Limits each manual run to at most 20 new images (default 12; each image at most 2 MB).
- New downloads go to `training_data/needs_review/` and are labelled `needs_review`.
- The workflow is manual-dispatch only and disabled by default. It does not run on every push.
- No image is automatically promoted to accepted training data. A human must verify the actual battle HUD, enemies, heroes/towers, and controls.

## Important limitation
This is a conservative source and image-shape filter, **not a trained visual classifier**. Some promotional landscape art may still pass and must be reviewed. No model training has been performed.
