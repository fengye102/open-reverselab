#!/usr/bin/env python3
"""Fetch scrape.center-style SPA APIs that sign requests with a front-end token.

The token algorithm was recovered from the site bundles (webpack module `7d92`):

    ts    = round(time.time())
    hex   = sha1(",".join([*args, ts])).hexdigest()
    token = base64(hex + "," + ts)

`args` are the values the page passes to the token function before the timestamp,
usually the request path and (for paged list endpoints) the offset. That single
function covers several sites in the series; only the argument list differs,
which is why the same script works for both /api/movie and /api/movie/<id>.

Usage:
    python scripts/ctf-website/spa_sign_fetch.py https://spa2.scrape.center/api/movie --arg 0 --limit 10
    python scripts/ctf-website/spa_sign_fetch.py https://spa6.scrape.center/api/movie --limit 10
    python scripts/ctf-website/spa_sign_fetch.py https://spa2.scrape.center/api/movie --pages 3 -o out.json

Notes:
  - Only use this against sites you own or practice targets that invite it
    (the scrape.center series is published for exactly this purpose).
  - The signature is bound to the path string and the timestamp, so each request
    needs a fresh token; never cache it.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import sys
import time
import urllib.parse
import urllib.request
from typing import Any

DEFAULT_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131 Safari/537.36"


def make_token(*args: Any, now: float | None = None) -> str:
    """Reproduce the page's token: base64(sha1_hex(args..., ts) + "," + ts)."""
    ts = str(round(now if now is not None else time.time()))
    digest = hashlib.sha1(",".join([*map(str, args), ts]).encode()).hexdigest()
    return base64.b64encode(f"{digest},{ts}".encode()).decode()


def fetch(url: str, token: str, referer: str, timeout: float) -> tuple[int, str]:
    sep = "&" if "?" in url else "?"
    signed = f"{url}{sep}token={urllib.parse.quote(token)}"
    req = urllib.request.Request(
        signed, headers={"User-Agent": DEFAULT_UA, "Referer": referer, "Accept": "application/json"}
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.status, resp.read().decode("utf-8", "replace")


def main() -> int:
    ap = argparse.ArgumentParser(description="Fetch a signed scrape.center-style API endpoint.")
    ap.add_argument("url", help="API url without the token parameter, e.g. https://spa2.scrape.center/api/movie")
    ap.add_argument(
        "--arg",
        action="append",
        default=None,
        help="extra token argument before the timestamp (repeatable); the path is always first",
    )
    ap.add_argument("--path", help="token path argument; defaults to the url path")
    ap.add_argument("--limit", type=int, default=0, help="page size; 0 leaves the url untouched")
    ap.add_argument("--pages", type=int, default=1, help="number of pages to walk with --limit")
    ap.add_argument(
        "--no-sign-offset",
        action="store_true",
        help="keep the offset out of the signature (endpoints whose signer only takes the path)",
    )
    ap.add_argument("--referer", default=None, help="Referer header; defaults to the origin root")
    ap.add_argument("--timeout", type=float, default=20.0)
    ap.add_argument("-o", "--output", help="write the merged JSON here instead of stdout")
    args = ap.parse_args()

    parsed = urllib.parse.urlsplit(args.url)
    token_path = args.path or parsed.path
    referer = args.referer or f"{parsed.scheme}://{parsed.netloc}/"

    collected: list[Any] = []
    meta: dict[str, Any] = {}
    for page in range(args.pages):
        url = args.url
        extra = list(args.arg or [])
        if args.limit:
            offset = page * args.limit
            base = url.split("?")[0]
            url = f"{base}?limit={args.limit}&offset={offset}"
            if not args.arg and not args.no_sign_offset:
                extra = [offset]  # paged list endpoints pass the offset to the signer
        token = make_token(token_path, *extra)
        status, body = fetch(url, token, referer, args.timeout)
        try:
            payload = json.loads(body)
        except json.JSONDecodeError:
            print(f"[{status}] non-JSON response: {body[:200]}", file=sys.stderr)
            return 2
        if isinstance(payload, dict) and isinstance(payload.get("results"), list):
            collected.extend(payload["results"])
            meta = {k: v for k, v in payload.items() if k != "results"}
        else:
            collected.append(payload)
        print(f"[{status}] page {page + 1}/{args.pages} -> {len(collected)} items", file=sys.stderr)

    result = {"meta": meta, "count": len(collected), "items": collected}
    text = json.dumps(result, ensure_ascii=False, indent=2)
    if args.output:
        with open(args.output, "w", encoding="utf-8") as handle:
            handle.write(text)
        print(f"wrote {args.output} ({len(collected)} items)", file=sys.stderr)
    else:
        print(text[:4000])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
