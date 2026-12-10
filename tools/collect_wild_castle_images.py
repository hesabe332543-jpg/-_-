#!/usr/bin/env python3
"""Collect Wild Castle screenshots from current and historical listing pages.

This is a conservative metadata/geometry filter, not a trained image classifier.
Every downloaded file stays in needs_review until a human approves it.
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
from urllib.parse import urljoin, urlparse
from urllib.request import Request, urlopen

APP_ID = "com.wildsky.wildcastle"
APP_NAME = "wild castle"
OUT = Path("training_data/needs_review")
META = Path("training_data/manifest.jsonl")
MAX_IMAGES = min(max(int(os.getenv("MAX_IMAGES", "12")), 1), 20)
MAX_BYTES = 2 * 1024 * 1024
MAX_PAGES = 10
MIN_WIDTH, MIN_HEIGHT = 480, 260
MIN_RATIO, MAX_RATIO = 1.40, 1.95
ALLOWED_IMAGE_HOSTS = {
    "play-lh.googleusercontent.com",
    "images.appbrain.com",
    "image.winudf.com",
    "img.apkmirror.com",
    "cdn.apkmirror.com",
    "is1-ssl.mzstatic.com",
    "static.mwm.ai",
    "images.appagg.com",
}
SOURCE_PAGES = [
    ("google_play_current", f"https://play.google.com/store/apps/details?id={APP_ID}&hl=en&gl=US"),
    ("appbrain_listing", "https://www.appbrain.com/app/wild-castle-tower-defense-td/com.wildsky.wildcastle"),
    ("apkmirror_versions", "https://www.apkmirror.com/apk/funovus/wild-castle-tower-defense-td/"),
    ("appagg_listing", "https://appagg.com/ios-games/strategy/wild-castle-tower-defense-td-35367338.html?hl=en"),
    ("mwm_listing", "https://mwm.ai/apps/wild-castle-tower-defense-td/1516523206"),
]


def get(url: str, limit: int = 12 * 1024 * 1024) -> bytes:
    req = Request(url, headers={"User-Agent": "Mozilla/5.0 (compatible; WildCastleScreenshotCollector/3.0)"})
    with urlopen(req, timeout=25) as response:
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("response exceeds size limit")
    return data


def allowed_image(url: str) -> bool:
    host = (urlparse(url).hostname or "").lower()
    return any(host == allowed or host.endswith("." + allowed) for allowed in ALLOWED_IMAGE_HOSTS)


class PageParser(HTMLParser):
    """Collect likely screenshot images and version-specific APKMirror pages."""
    def __init__(self, base_url: str, source: str):
        super().__init__(convert_charrefs=True)
        self.base_url = base_url
        self.source = source
        self.images: list[tuple[str, str]] = []
        self.version_pages: list[str] = []
        self.anchor = ""
        self.anchor_href = ""
        self.anchor_image_context = False

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag.lower() == "a":
            self.anchor_href = urljoin(self.base_url, a.get("href", ""))
            self.anchor = a.get("title", "")
            self.anchor_image_context = False
        elif tag.lower() == "img":
            alt = " ".join((a.get("alt", ""), a.get("title", ""), self.anchor))
            candidates = [a.get("src", ""), a.get("data-src", ""), a.get("data-original", "")]
            srcset = a.get("srcset", "")
            if srcset:
                candidates.extend(part.strip().split()[0] for part in srcset.split(",") if part.strip())
            for candidate in candidates:
                if not candidate:
                    continue
                url = urljoin(self.base_url, html.unescape(candidate))
                # Source pages are game-specific. Still require screenshot/game text,
                # or a versioned APKMirror page context, and a known image CDN.
                text_hint = (alt + " " + url).lower()
                screenshot_hint = any(k in text_hint for k in ("screenshot", "wild-castle", "wild castle", "wildcastle"))
                if screenshot_hint and allowed_image(url):
                    self.images.append((url, alt or self.source))
        elif tag.lower() == "source":
            src = a.get("src", "")
            if src:
                url = urljoin(self.base_url, src)
                if allowed_image(url) and "wild" in (self.base_url + url).lower():
                    self.images.append((url, self.source))

    def handle_data(self, data):
        text = data.strip()
        if self.anchor_href and text:
            self.anchor += " " + text
            if self.source == "apkmirror_versions":
                href = self.anchor_href.lower()
                if "wild-castle-tower-defense-td" in href and "release" in href:
                    self.version_pages.append(self.anchor_href)

    def handle_endtag(self, tag):
        if tag.lower() == "a":
            self.anchor = ""
            self.anchor_href = ""


def parse_page(source: str, page_url: str, body: str):
    parser = PageParser(page_url, source)
    parser.feed(body)
    return parser.images, parser.version_pages


def main():
    if os.getenv("ENABLE_UNREVIEWED_COLLECTION") != "1":
        print("[PAUSED] Start manually with ENABLE_UNREVIEWED_COLLECTION=1.")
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
                pass

    pages = list(SOURCE_PAGES)
    seen_pages = {url for _, url in pages}
    all_candidates: list[tuple[str, str, str]] = []
    page_count = 0
    while pages and page_count < MAX_PAGES:
        source, page_url = pages.pop(0)
        page_count += 1
        try:
            body = get(page_url).decode("utf-8", "ignore")
            images, version_pages = parse_page(source, page_url, body)
            all_candidates.extend((url, source, alt) for url, alt in images)
            if source == "apkmirror_versions":
                for version_url in version_pages:
                    if version_url not in seen_pages and len(seen_pages) < MAX_PAGES + len(SOURCE_PAGES):
                        seen_pages.add(version_url)
                        pages.append(("apkmirror_version_page", version_url))
            print(f"[SOURCE] {source}: {len(images)} image candidates")
        except Exception as exc:
            print(f"[SOURCE-SKIP] {source}: {type(exc).__name__}: {exc}")

    unique = []
    seen_urls = set()
    for item in all_candidates:
        if item[0] not in seen_urls:
            seen_urls.add(item[0])
            unique.append(item)

    print(f"[INFO] Unique image URLs across current/older listings: {len(unique)}")
    added = 0
    for image_url, source, alt in unique:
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
                print(f"[SKIP] dimensions {width}x{height}: {source}")
                continue
            ext = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp"}.get(fmt)
            if not ext:
                continue
            filename = f"{source}_{digest[:12]}{ext}"
            (OUT / filename).write_bytes(data)
            record = {
                "file": f"needs_review/{filename}",
                "sha256": digest,
                "width": width,
                "height": height,
                "bytes": len(data),
                "source": source,
                "source_page": next((p for s, p in SOURCE_PAGES if s == source), image_url),
                "image_url": image_url,
                "source_alt": alt[:300],
                "collected_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                "label": "needs_review",
            }
            records.append(json.dumps(record, ensure_ascii=False))
            known.add(digest)
            added += 1
            print(f"[REVIEW] {filename} ({width}x{height}, {source})")
        except Exception as exc:
            print(f"[SKIP] {source}: {type(exc).__name__}: {exc}")

    META.write_text("\n".join(records) + ("\n" if records else ""), encoding="utf-8")
    print(f"New review candidates: {added}; manifest rows: {len(records)}")
    print("No image is automatically approved for training.")


if __name__ == "__main__":
    main()
