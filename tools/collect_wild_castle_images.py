#!/usr/bin/env python3
"""Collect only screenshot-labelled images from the official Wild Castle listing."""
from __future__ import annotations
import hashlib, html, json, os, re, time
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse
from urllib.request import Request, urlopen

APP_ID = "com.wildsky.wildcastle"
SOURCES = [
    ("google_play", f"https://play.google.com/store/apps/details?id={APP_ID}&hl=en&gl=US"),
]
OUT = Path("training_data/images")
META = Path("training_data/manifest.jsonl")
MAX_IMAGES = int(os.getenv("MAX_IMAGES", "35"))
MAX_BYTES = 3 * 1024 * 1024
ALLOWED_HOST = "play-lh.googleusercontent.com"

def get(url: str) -> bytes:
    req = Request(url, headers={"User-Agent": "Mozilla/5.0 (compatible; WildAIResearch/1.0)"})
    with urlopen(req, timeout=25) as response:
        return response.read(12 * 1024 * 1024 + 1)

class ScreenshotImageParser(HTMLParser):
    """Accept image URLs only when their own alt text says Screenshot."""
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.urls = []
    def handle_starttag(self, tag, attrs):
        if tag.lower() != "img":
            return
        values = dict(attrs)
        alt = values.get("alt", "")
        if not re.search(r"\bscreenshot\b", alt, re.I):
            return
        for key in ("src", "data-src", "data-screenshot-url"):
            value = values.get(key, "")
            if value:
                self.urls.append(value)
        srcset = values.get("srcset", "")
        if srcset:
            self.urls.extend(part.strip().split()[0] for part in srcset.split(",") if part.strip())

def extract_images(page: str):
    page = html.unescape(page).replace(r"\u003d", "=").replace(r"\u0026", "&").replace(r"\/", "/")
    parser = ScreenshotImageParser()
    parser.feed(page)
    seen = set()
    for raw_url in parser.urls:
        url = raw_url.replace("&amp;", "&")
        if url.startswith("//"):
            url = "https:" + url
        host = (urlparse(url).hostname or "").lower()
        if host != ALLOWED_HOST:
            continue
        if url not in seen:
            seen.add(url)
            yield url

def main():
    if os.getenv("ENABLE_UNREVIEWED_COLLECTION") != "1":
        print("[PAUSED] Collection is disabled. Set ENABLE_UNREVIEWED_COLLECTION=1 to run.")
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
        urls = list(extract_images(page))
        print(f"[INFO] {source}: found {len(urls)} screenshot-labelled image URLs")
        for image_url in urls:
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
                    "label": "unlabeled_candidate"
                }
                records.append(json.dumps(record, ensure_ascii=False))
                known.add(digest)
                downloaded += 1
                print(f"[OK] {filename} ({width}x{height})")
            except Exception as exc:
                print(f"[WARN] image skipped: {exc}")
    META.write_text("\n".join(records) + ("\n" if records else ""), encoding="utf-8")
    print(f"New candidates: {downloaded}; total manifest rows: {len(records)}")
    print("Candidates still require visual review and annotation before training.")

if __name__ == "__main__":
    main()
