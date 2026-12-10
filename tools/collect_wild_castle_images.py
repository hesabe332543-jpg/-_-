#!/usr/bin/env python3
"""Collect publicly displayed Wild Castle screenshots for a reviewable vision dataset.

Only downloads image URLs exposed by the public store/listing pages below.
It does not bypass logins, paywalls, CAPTCHAs, or access controls.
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
    with urlopen(req, timeout=25) as r:
        return r.read(12 * 1024 * 1024 + 1)

def extract_images(page: str):
    page = html.unescape(page).replace(r"\\u003d", "=").replace(r"\\u0026", "&").replace(r"\\/", "/")
    candidates = re.findall(r'https?://[^\\"\'<>\\s]+', page)
    seen = set()
    for raw in candidates:
        url = raw.rstrip("),;")
        host = (urlparse(url).hostname or "").lower()
        if not any(host == h or host.endswith("." + h) for h in ALLOWED_HOSTS):
            continue
        if not re.search(r'\.(?:png|jpe?g|webp)(?:[?=&]|$)|googleusercontent\\.com/', url, re.I):
            continue
        # Prefer screenshot-sized Google Play images; discard tiny icons/avatars.
        if "play-lh.googleusercontent.com" in host:
            url = re.sub(r'=w\d+-h\d+[^&]*$', '=w1200-h2400', url)
        if url not in seen:
            seen.add(url)
            yield url

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    known = set()
    if META.exists():
        for line in META.read_text(encoding="utf-8").splitlines():
            try: known.add(json.loads(line)["sha256"])
            except Exception: pass
    records = []
    if META.exists():
        records = [x for x in META.read_text(encoding="utf-8").splitlines() if x.strip()]
    downloaded = 0
    for source, page_url in SOURCES:
        if downloaded >= MAX_IMAGES: break
        try:
            page = get(page_url).decode("utf-8", "ignore")
        except Exception as exc:
            print(f"[WARN] source unavailable {source}: {exc}")
            continue
        for image_url in extract_images(page):
            if downloaded >= MAX_IMAGES: break
            try:
                data = get(image_url)
                if len(data) < 12 or len(data) > MAX_BYTES: continue
                if data[:3] != b"\\xff\\xd8\\xff" and not data.startswith(b"\\x89PNG") and not data.startswith(b"RIFF"):
                    continue
                digest = hashlib.sha256(data).hexdigest()
                if digest in known: continue
                # Verify actual image dimensions; ignore app icons and tiny assets.
                try:
                    from PIL import Image
                    import io
                    im = Image.open(io.BytesIO(data))
                    w, h = im.size
                    if w < 350 or h < 250: continue
                    if w < h and h < 500: continue
                    ext = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp"}.get(im.format)
                    if not ext: continue
                except Exception:
                    continue
                filename = f"{source}_{digest[:12]}{ext}"
                (OUT / filename).write_bytes(data)
                rec = {"file": f"images/{filename}", "sha256": digest, "width": w,
                       "height": h, "bytes": len(data), "source": source,
                       "source_page": page_url, "image_url": image_url,
                       "collected_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                       "label": "unlabeled"}
                records.append(json.dumps(rec, ensure_ascii=False))
                known.add(digest); downloaded += 1
                print(f"[OK] {filename} ({w}x{h})")
            except Exception as exc:
                print(f"[WARN] image skipped: {exc}")
    META.write_text("\n".join(records) + ("\n" if records else ""), encoding="utf-8")
    print(f"New images: {downloaded}; total manifest rows: {len(records)}")
    print("Images are unlabeled examples, not verified training labels.")

if __name__ == "__main__":
    main()
