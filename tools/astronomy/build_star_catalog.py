#!/usr/bin/env python3
"""Reproducible offline import of the HYG Database v4.1 star catalog.

Source: Astronomy Nexus HYG Database v4.1 (David Nash), distributed under
CC BY-SA 4.0. Pure Python 3 standard library; no third-party packages.

The earlier BSC5 (Yale) source was dropped after a license audit: HEASARC
notes the Yale/authors' rights in BSC5P are not documented, so the game
uses HYG instead, whose CC BY-SA 4.0 license is explicit. Only the derived
binary data file is under CC BY-SA 4.0; the game code stays MIT. See
data/astronomy/LICENSE and work/astronomical-sky.md section 2.

Downloads hygdata_v41.csv, drops the Sun, filters valid stars with
mag <= 6.0, sorts them by mag ascending and writes a compact binary
runtime catalog plus a manifest with SHA-256 hashes:

    data/astronomy/hyg_stars.bin    AST1 header, 16 bytes per star
    data/astronomy/MANIFEST.json    provenance, hashes, control stars
    data/astronomy/ATTRIBUTION.txt  human-readable attribution

HYG CSV units (verified against the file header): ``ra`` is in HOURS
(0..24), ``dec`` in DEGREES (-90..+90), ``ci`` is B-V (empty = none),
``hr`` is the HR catalogue number (empty = none), ``mag`` visual magnitude.

Binary layout (all little-endian):
    header: 4s magic "AST1", u32 version=1, u32 count, u32 reserved=0
    record: f32 ra_rad, f32 dec_rad, i16 vmag_milli, i16 bv_milli,
            u16 hr_id, u16 flags (bit 0: valid B-V, else fallback 0.45)

Usage:
    python tools/astronomy/build_star_catalog.py [--input <hygdata_v41.csv>]
        [--url <csv URL>] [--max-mag 6.0] [--output-dir data/astronomy]

Telescope faint supplement (IV-E1) -- same AST1 format, stars with
6.0 < mag <= 8.0 only, loaded lazily by the telescope renderer:
    python tools/astronomy/build_star_catalog.py --min-mag 6.0 --max-mag 8.0
        --binary-name hyg_faint_stars.bin
        --manifest-name HYG_FAINT_MANIFEST.json

--input replays the build offline from a local copy. Multiple download
URLs are tried in order; the URL that supplied the input is recorded.
"""

import argparse
import csv
import hashlib
import io
import json
import math
import struct
import sys
import urllib.request
from pathlib import Path

DEFAULT_CATALOG_URLS = [
    "https://raw.githubusercontent.com/astronexus/HYG-Database/main/hyg/CURRENT/hygdata_v41.csv",
]

REQUIRED_COLUMNS = ["id", "hr", "proper", "ra", "dec", "mag", "ci"]

# HR numbers of well-known control stars (incl. Mintaka HR 1852, delta Ori,
# at dec -00 17 57 = -0.299 deg: exercises negative-decimal degrees).
CONTROL_HR_IDS = [424, 2491, 7001, 2061, 1713, 7924, 7557, 5340, 4301, 5191, 1708, 3982, 1457, 1852]

ATTRIBUTION_TEXT = """HYG Database v4.1 -- David Nash / Astronomy Nexus
https://github.com/astronexus/HYG-Database

The star positions, magnitudes and colours in data/astronomy/hyg_stars.bin
were derived from the HYG Database v4.1 (hygdata_v41.csv), a curated
compilation based on the Hipparcos, Yale Bright Star, Gliese and other
catalogues. HYG v4.1 and this derived data file are licensed under the
Creative Commons Attribution-ShareAlike 4.0 International License
(CC BY-SA 4.0); see data/astronomy/LICENSE for the full license text and
the scope note (the game code itself remains MIT-licensed).

Suggested citation: Nash, D. (Astronomy Nexus), HYG Database v4.1,
https://github.com/astronexus/HYG-Database (CC BY-SA 4.0).
"""


def download(urls, label):
    """Try each URL in order; return (bytes, url) of the first success."""
    last_error = None
    for url in urls:
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "vlacky-star-catalog/2.0"})
            with urllib.request.urlopen(request, timeout=120) as response:
                return response.read(), url
        except Exception as error:  # noqa: BLE001 - report every tried URL
            last_error = error
            print(f"warning: {label} download failed for {url}: {error}", file=sys.stderr)
    raise RuntimeError(f"could not download {label} from any of {urls}: {last_error}")


def parse_float(text):
    text = (text or "").strip()
    if not text:
        return None
    try:
        value = float(text)
    except ValueError:
        return None
    return value if math.isfinite(value) else None


def parse_int(text):
    text = (text or "").strip()
    if not text:
        return None
    try:
        return int(text)
    except ValueError:
        return None


def parse_catalog(text, max_mag, min_mag_exclusive=None):
    """Parse HYG CSV; keep valid stars with mag <= max_mag (Sun excluded).

    With min_mag_exclusive set (telescope faint supplement, IV-E1), only
    stars with min_mag_exclusive < mag <= max_mag are kept; the default
    (None) keeps the plain mag <= max_mag prefix used for hyg_stars.bin."""
    reader = csv.DictReader(io.StringIO(text))
    missing = [name for name in REQUIRED_COLUMNS if name not in (reader.fieldnames or [])]
    if missing:
        raise RuntimeError(f"HYG CSV is missing required columns: {missing}")
    stars = []
    seen_keys = set()
    skipped = {"sun": 0, "invalid": 0, "duplicate": 0, "too_faint": 0, "no_magnitude": 0}
    for row in reader:
        star_id = parse_int(row.get("id"))
        proper = (row.get("proper") or "").strip()
        mag = parse_float(row.get("mag"))
        if star_id == 0 or proper == "Sol" or (mag is not None and mag < -2.0):
            skipped["sun"] += 1
            continue
        if mag is None:
            skipped["no_magnitude"] += 1
            continue
        if mag > max_mag:
            skipped["too_faint"] += 1
            continue
        if min_mag_exclusive is not None and mag <= min_mag_exclusive:
            skipped["below_range"] = skipped.get("below_range", 0) + 1
            continue
        ra_hours = parse_float(row.get("ra"))
        dec_degrees = parse_float(row.get("dec"))
        if ra_hours is None or dec_degrees is None or not (0.0 <= ra_hours < 24.0) or not (-90.0 <= dec_degrees <= 90.0):
            skipped["invalid"] += 1
            continue
        hr_id = parse_int(row.get("hr")) or 0
        key = hr_id if hr_id > 0 else -(star_id or 0) - 1
        if key in seen_keys:
            skipped["duplicate"] += 1
            continue
        seen_keys.add(key)
        stars.append({
            "hr_id": hr_id,
            "name": proper,
            "ra_rad": ra_hours * (math.pi / 12.0),
            "dec_rad": math.radians(dec_degrees),
            "ra_hours": ra_hours,
            "dec_deg": dec_degrees,
            "vmag": mag,
            "bv": parse_float(row.get("ci")),
        })
    stars.sort(key=lambda star: (star["vmag"], star["hr_id"]))
    return stars, skipped


def write_binary(path, stars):
    payload = bytearray()
    payload += struct.pack("<4sIII", b"AST1", 1, len(stars), 0)
    for star in stars:
        has_bv = star["bv"] is not None
        bv_value = star["bv"] if has_bv else 0.45
        payload += struct.pack(
            "<ffhhHH",
            star["ra_rad"],
            star["dec_rad"],
            int(round(star["vmag"] * 1000.0)),
            int(round(bv_value * 1000.0)),
            star["hr_id"],
            1 if has_bv else 0,
        )
    path.write_bytes(bytes(payload))
    return hashlib.sha256(bytes(payload)).hexdigest()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--input", help="local hygdata_v41.csv copy for offline replay")
    parser.add_argument("--url", action="append", help="CSV URL (repeatable, tried in order)")
    parser.add_argument("--max-mag", type=float, default=6.0)
    parser.add_argument("--min-mag", type=float, default=None,
                        help="exclusive lower magnitude bound (telescope faint supplement: 6.0)")
    parser.add_argument("--binary-name", default="hyg_stars.bin",
                        help="output binary file name (default: hyg_stars.bin)")
    parser.add_argument("--manifest-name", default="MANIFEST.json",
                        help="output manifest file name (default: MANIFEST.json)")
    parser.add_argument("--output-dir", type=Path, default=Path(__file__).resolve().parents[2] / "data" / "astronomy")
    args = parser.parse_args(argv)

    if args.input:
        raw = Path(args.input).read_bytes()
        source_url = f"local file: {args.input}"
    else:
        raw, source_url = download(args.url or DEFAULT_CATALOG_URLS, "catalog")
    input_sha256 = hashlib.sha256(raw).hexdigest()
    text = raw.decode("utf-8", errors="replace")

    stars, skipped = parse_catalog(text, args.max_mag, args.min_mag)
    if not stars:
        raise RuntimeError("no valid stars parsed from the input catalog")

    output_dir = args.output_dir
    output_dir.mkdir(parents=True, exist_ok=True)
    binary_path = output_dir / args.binary_name
    output_sha256 = write_binary(binary_path, stars)

    by_hr = {star["hr_id"]: star for star in stars if star["hr_id"] > 0}
    control_stars = []
    for hr_id in CONTROL_HR_IDS:
        star = by_hr.get(hr_id)
        if star is None:
            if args.min_mag is None:
                raise RuntimeError(f"control star HR {hr_id} missing from the filtered catalog")
            continue  # range supplement (e.g. 6 < mag <= 8) excludes the bright controls
        control_stars.append({
            "hr_id": hr_id,
            "name": star["name"],
            "vmag": star["vmag"],
            "bv": star["bv"],
            "ra_hours": round(star["ra_hours"], 6),
            "dec_deg": round(star["dec_deg"], 6),
        })

    manifest = {
        "format": "AST1 version 1: header (magic, version, count, reserved) + 16-byte little-endian records (ra_rad f32, dec_rad f32, vmag_milli i16, bv_milli i16, hr_id u16, flags u16)",
        "source": "HYG Database v4.1 (Astronomy Nexus, David Nash)",
        "source_url": source_url,
        "license": "CC BY-SA 4.0 (data file hyg_stars.bin only; game code remains MIT)",
        "license_url": "https://creativecommons.org/licenses/by-sa/4.0/legalcode",
        "attribution": "David Nash / Astronomy Nexus; HYG v4.1 compiled from Hipparcos, Yale Bright Star, Gliese and other catalogues",
        "input_sha256": input_sha256,
        "output_sha256": output_sha256,
        "star_count": len(stars),
        "max_mag": args.max_mag,
        "magnitude_range": {"min": stars[0]["vmag"], "max": stars[-1]["vmag"]},
        "skipped": skipped,
        "units": "HYG ra in hours (0..24) -> ra_rad = ra * pi/12; dec in degrees -> dec_rad = radians(dec); ci = B-V (empty -> fallback 0.45, flag bit 0 = 0); hr empty -> 0",
        "control_stars": control_stars,
        "build_command": "python tools/astronomy/build_star_catalog.py --input <hygdata_v41.csv> (offline replay) or without --input to download v4.1",
    }
    if args.min_mag is not None:
        # Telescope faint supplement (IV-E1): stars strictly between the
        # bright catalog limit and --max-mag, in the same AST1 format.
        manifest["min_mag_exclusive"] = args.min_mag
        manifest["binary_file"] = args.binary_name
        manifest["license"] = ("CC BY-SA 4.0 (data file " + args.binary_name
                               + " only; game code remains MIT)")
        manifest["role"] = "faint supplement for the telescope only (loaded lazily); bright stars up to mag 6.0 live in hyg_stars.bin"
        manifest["build_command"] = (
            "python tools/astronomy/build_star_catalog.py --min-mag 6.0 --max-mag 8.0 "
            "--binary-name hyg_faint_stars.bin --manifest-name HYG_FAINT_MANIFEST.json "
            "(offline replay: add --input <hygdata_v41.csv>)")
    (output_dir / args.manifest_name).write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    if args.binary_name == "hyg_stars.bin":
        # Only the main catalog owns ATTRIBUTION.txt. (Pre-existing note:
        # later stages appended their own sections to that file by hand --
        # the Milky Way SVS 4851 block included -- so a main rebuild
        # still rewrites it; the faint telescope build must not.)
        (output_dir / "ATTRIBUTION.txt").write_text(ATTRIBUTION_TEXT, encoding="utf-8")

    print(f"stars: {len(stars)} (mag {stars[0]['vmag']} .. {stars[-1]['vmag']}), skipped: {skipped}")
    print(f"wrote {binary_path} sha256={output_sha256}")
    print(f"input sha256={input_sha256} from {source_url}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
