#!/usr/bin/env python3
"""Collect conservative Wild Castle screenshot candidates for human review.

This is a source/metadata filter, not an AI image classifier. Nothing is
promoted to accepted training data automatically.
"""
from __future__ import annotations

import hashlib
import html
import io
import json
import os
import re
import time
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse
from urllib.request import Request, urlopen

APP_ID = "com.wildsky.wildcastle"
PAGE_URL = f"https://play.google.com/store/apps/details?id={APP_ID}&hl=en&gl=US"
OUT = Path("training_data/needs_review")
META = Path("training_data/manifest.jsonl")
MAX_IMAGES = min(max(int(os.getenv("MAX_IMAGES", "12")), 1), 20)
MAX_BYTES = 2 * 1024 * 1024
MIN_WIDTH = 480
MIN_HEIGHT = 260
MIN_RATIO = 1.40
MAX_RATIO = 1.95
ALLOWED_HOST = "play-lh.googleusercontent.com"


def get(url: str, limit: int = 12 * 1024 * 1024) -> bytes:
    req = Request(url, headers={"User-Agent": "Mozilla/5.0 (compatible; WildCastleDatasetBot/2.0)"})
    with urlopen(req, timeout=25) as response:
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("response exceeds size limit")
    return data


class ScreenshotParser(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.urls: list[tuple[str, str]] = []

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
                self.urls.append((value, alt))
        srcset = values.get("srcset", "")
        if srcset:
            for part in srcset.split(","):
                if part.strip():
                    self.urls.append((part.strip().split()[0], alt))


def extract_images(page: str):
    page = html.unescape(page).replace(r"\\u003d", "=").replace(r"\\u0026", "&").replace(r"\\/", "/")
    parser = ScreenshotParser()
    parser.feed(page)
    seen = set()
    for raw_url, alt in parser.urls:
        url = raw_url.replace("&amp;", "&")
        if url.startswith("//"):
            url = "https:" + url
        if (urlparse(url).hostname or "").lower() != ALLOWED_HOST:
            continue
        if url not in seen:
            seen.add(url)
            yield url, alt


def main():
    if os.getenv("ENABLE_UNREVIEWED_COLLECTION") != "1":
        print("[PAUSED] Run manually with ENABLE_UNREVIEWED_COLLECTION=1.")
        return

    from PIL import Image

    OUT.mkdir(parents=True, exist_ok=True)
    records = []
    known = set()
    if META.exists():
        for line in META.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            records.append(line)
            try:
                known.add(json.loads(line)["sha256"])
            except (ValueError, KeyError):
                continue

    page = get(PAGE_URL).decode("utf-8", "ignore")
    candidates = list(extract_images(page))
    print(f"[INFO] Official listing screenshot-labelled URLs: {len(candidates)}")
    added = 0
    for image_url, alt in candidates:
        if added >= MAX_IMAGES:
            break
        try:
            data = get(image_url, MAX_BYTES)
            if len(data) < 128:
                continue
            digest = hashlib.sha256(data).hexdigest()
            if digest in known:
                continue
            with Image.open(io.BytesIO(data)) as image:
                image.verify()
            with Image.open(io.BytesIO(data)) as image:
                width, height = image.size
                fmt = image.format
            ratio = width / height
            if width < MIN_WIDTH or height < MIN_HEIGHT or not MIN_RATIO <= ratio <= MAX_RATIO:
                print(f"[SKIP] unsuitable dimensions {width}x{height}")
                continue
            ext = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp"}.get(fmt)
            if not ext:
                continue
            filename = f"google_play_{digest[:12]}{ext}"
            (OUT / filename).write_bytes(data)
            record = {
                "file": f"needs_review/{filename}",
                "sha256": digest,
                "width": width,
                "height": height,
                "bytes": len(data),
                "source": "google_play_official_screenshot_gallery",
                "source_page": PAGE_URL,
                "image_url": image_url,
                "source_alt": alt,
                "collected_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                "label": "needs_review",
            }
            records.append(json.dumps(record, ensure_ascii=False))
            known.add(digest)
            added += 1
            print(f"[REVIEW] {filename} ({width}x{height})")
        except Exception as exc:
            print(f"[SKIP] {type(exc).__name__}: {exc}")

    META.write_text("\n".join(records) + ("\n" if records else ""), encoding="utf-8")
    print(f"New review candidates: {added}; manifest rows: {len(records)}")
    print("No image is approved for training without human visual review.")


if __name__ == "__main__":
    main()
