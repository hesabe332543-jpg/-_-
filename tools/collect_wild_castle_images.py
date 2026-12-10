#!/usr/bin/env python3
"""Collect candidate images from public Wild Castle listing pages.

IMPORTANT: This broad URL scraper is not sufficiently precise for training.
It is disabled by default until the candidate source filter is reviewed.
"""
from __future__ import annotations
import hashlib, html, json, os, re, time
from pathlib import Path
from urllib.parse import urlparse
from urllib.request import Request, urlopen

APP_ID = "com.wildsky.wildcastle"
SOURCES = [
    ("google_play", f"https://play.google.com/store/apps/details?id={APP_ID}&hl=en&gl=US"),
    ("google_play_ar", f"https://play.google.com/store/apps/details?id={APP_ID}&hl=ar&gl=YE"),
    ("appbrain", f"https://www.appbrain.com/app/wild-castle-tower-defense-td/{APP_ID}"),
]
OUT = Path("training_data/images")
META = Path("training_data/manifest.jsonl")
MAX_IMAGES = int(os.getenv("MAX_IMAGES", "60"))
MAX_BYTES = 3 * 1024 * 1024
ALLOWED_HOSTS = ("play-lh.googleusercontent.com", "www.appbrain.com", "images.appbrain.com")

def get(url: str) -> bytes:
    req = Request(url, headers={"User-Agent": "Mozilla/5.0 (compatible; WildAIResearch/1.0)"})
    with urlopen(req, timeout=25) as response:
        return response.read(12 * 1024 * 1024 + 1)

def extract_images(page: str):
    page = html.unescape(page).replace(r"\u003d", "=").replace(r"\u0026", "&").replace(r"\/", "/")
    candidates = re.findall(r"""https?://[^"'< >\s]+""", page)
    seen = set()
    for url in candidates:
        url = url.rstrip("),;")
        host = (urlparse(url).hostname or "").lower()
        if not any(host == allowed or host.endswith("." + allowed) for allowed in ALLOWED_HOSTS):
            continue
        if "play-lh.googleusercontent.com" not in host and not re.search(r"\.(?:png|jpe?g|webp)(?:[?=&]|$)", url, re.I):
            continue
        if url not in seen:
            seen.add(url)
            yield url

def main():
    if os.getenv("ENABLE_UNREVIEWED_COLLECTION") != "1":
        print("[PAUSED] Broad page scraping previously included unrelated apps and promotional art.")
        print("No files were downloaded or changed. Keep this disabled until source filtering is fixed.")
        return

    OUT.mkdir(parents=True, exist_ok=True)
    known, records = set(), []
    if META.exists():
        for line in META.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            records.append(line)
            try:
                known.add(json.loads(line)["sha256"])
            except Exception:
                pass
    downloaded = 0
    for source, page_url in SOURCES:
        if downloaded >= MAX_IMAGES:
            break
        try:
            page = get(page_url).decode("utf-8", "ignore")
        except Exception as exc:
            print(f"[WARN] source unavailable {source}: {exc}")
            continue
        for image_url in extract_images(page):
            if downloaded >= MAX_IMAGES:
                break
            try:
                data = get(image_url)
                if len(data) < 12 or len(data) > MAX_BYTES:
                    continue
                if not (data.startswith(b"\xff\xd8\xff") or data.startswith(b"\x89PNG") or data.startswith(b"RIFF")):
                    continue
                digest = hashlib.sha256(data).hexdigest()
                if digest in known:
                    continue
                try:
                    from PIL import Image
                    import io
                    im = Image.open(io.BytesIO(data))
                    width, height = im.size
                    if width < 350 or height < 250:
                        continue
                    ext = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp"}.get(im.format)
                    if not ext:
                        continue
                except Exception:
                    continue
                filename = f"{source}_{digest[:12]}{ext}"
                (OUT / filename).write_bytes(data)
                record = {
                    "file": f"images/{filename}", "sha256": digest,
                    "width": width, "height": height, "bytes": len(data),
                    "source": source, "source_page": page_url, "image_url": image_url,
                    "collected_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                    "label": "unlabeled"
                }
                records.append(json.dumps(record, ensure_ascii=False))
                known.add(digest)
                downloaded += 1
                print(f"[OK] {filename} ({width}x{height})")
            except Exception as exc:
                print(f"[WARN] image skipped: {exc}")
    META.write_text("\n".join(records) + ("\n" if records else ""), encoding="utf-8")
    print(f"New images: {downloaded}; total manifest rows: {len(records)}")
    print("Images are candidates only; they need human review and annotation before training.")

if __name__ == "__main__":
    main()
