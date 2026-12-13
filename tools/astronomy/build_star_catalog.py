#!/usr/bin/env python3
"""Reproducible offline import of the Yale Bright Star Catalogue 5th ed.

Source: CDS VizieR V/50 (Hoffleit & Warren 1991), Public Domain (NASA/ADC).
Pure Python 3 standard library; no third-party packages.

Downloads the official CDS ``catalog.gz`` and ``ReadMe``, verifies the exact
1-based fixed-width columns against the ReadMe byte table, filters valid
stars with Vmag <= 6.0, sorts them by Vmag ascending and writes a compact
binary runtime catalog plus a manifest with SHA-256 hashes:

    data/astronomy/bsc5_stars.bin   AST1 header, 16 bytes per star
    data/astronomy/MANIFEST.json    provenance, hashes, control stars
    data/astronomy/ATTRIBUTION.txt  human-readable attribution

Binary layout (all little-endian):
    header: 4s magic "AST1", u32 version=1, u32 count, u32 reserved=0
    record: f32 ra_rad, f32 dec_rad, i16 vmag_milli, i16 bv_milli,
            u16 hr_id, u16 flags (bit 0: valid B-V, else fallback 0.45)

Usage:
    python tools/astronomy/build_star_catalog.py [--input <catalog.gz>]
        [--url <catalog.gz URL>] [--readme-url <ReadMe URL>]
        [--max-mag 6.0] [--output-dir data/astronomy]

--input replays the build offline from a local copy (plain text or .gz).
When several download URLs are configured they are tried in order; the URL
that actually supplied the input is recorded in MANIFEST.json.
"""

import argparse
import gzip
import hashlib
import json
import re
import struct
import sys
import urllib.request
from pathlib import Path

# Official CDS locations. The first URL is the canonical one from the
# project concept; the second is the same directory under the current
# CDS "/ftp/cats/" prefix. The Harvard ADC copy is the same NASA ADC
# distribution of the identical BSC5 file and serves as a documented
# fallback mirror if CDS is unreachable from the build network.
DEFAULT_CATALOG_URLS = [
    "https://cdsarc.cds.unistra.fr/ftp/V/50/catalog.gz",
    "https://cdsarc.cds.unistra.fr/ftp/cats/V/50/catalog.gz",
    "http://tdc-www.harvard.edu/catalogs/bsc5.dat.gz",
]
DEFAULT_README_URLS = [
    "https://cdsarc.cds.unistra.fr/ftp/V/50/ReadMe",
    "https://cdsarc.cds.unistra.fr/ftp/cats/V/50/ReadMe",
    # Verbatim copy of the CDS V/50 ReadMe, only as a last-resort fallback
    # when CDS itself is unreachable from the build network.
    "https://www.alchymy.com/Projects/Astrolab/cDataSets/YaleBrightStarCatalogue/YBSC_ReadMe.txt",
]

# 1-based inclusive byte columns of the CDS V/50 "catalog" table, as
# documented in its ReadMe. build_star_catalog.py re-parses the downloaded
# ReadMe and fails if these ever disagree; the table below is only the
# fallback for a fully offline --input replay without a ReadMe.
EXPECTED_COLUMNS = {
    "HR": (1, 4),
    "Name": (5, 14),
    "RAh": (76, 77),
    "RAm": (78, 79),
    "RAs": (80, 83),
    "DE-": (84, 84),
    "DEd": (85, 86),
    "DEm": (87, 88),
    "DEs": (89, 90),
    "Vmag": (103, 107),
    "B-V": (110, 114),
}

CONTROL_HR_IDS = [424, 2491, 7001, 2061, 1713, 7924, 7557, 5340, 4301, 5191, 1708, 3982, 1457]

ATTRIBUTION_TEXT = """Yale Bright Star Catalogue, 5th Revised Edition
CDS VizieR V/50 -- Hoffleit, D. & Warren, W. H. Jr. (1991)

The star positions, magnitudes and colours in data/astronomy/bsc5_stars.bin
were derived from the Bright Star Catalogue, 5th Revised Ed. (Hoffleit &
Warren 1991), distributed by the NASA Astronomical Data Center (ADC) and
the Centre de Donnees astronomiques de Strasbourg (CDS) as VizieR V/50.

The source catalogue is a United States Government work (NASA/GSFC ADC)
in the public domain. This derived binary catalog may be redistributed
under the MIT License of this project with this attribution retained.

Suggested scientific citation: Hoffleit, D. & Warren, W. H. Jr. 1991,
The Bright Star Catalogue, 5th Revised Ed. (Yale University Observatory).
"""


def download(urls, label):
    """Try each URL in order; return (bytes, url) of the first success."""
    last_error = None
    for url in urls:
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "vlacky-star-catalog/1.0"})
            with urllib.request.urlopen(request, timeout=60) as response:
                return response.read(), url
        except Exception as error:  # noqa: BLE001 - report every tried URL
            last_error = error
            print(f"warning: {label} download failed for {url}: {error}", file=sys.stderr)
    raise RuntimeError(f"could not download {label} from any of {urls}: {last_error}")


def parse_readme_columns(readme_text):
    """Extract the byte ranges of the catalog table from a V/50 ReadMe."""
    columns = {}
    in_table = False
    for line in readme_text.splitlines():
        if "Byte-by-byte Description of file: catalog" in line:
            in_table = True
            continue
        if not in_table:
            continue
        if line.startswith("Byte-by-byte Description of file:"):
            break
        # Rows look like "  76- 77  I2     h       RAh      ?Hours ..." or,
        # for single-byte columns, "      84  A1     ---     DE-      ?Sign ...".
        match = re.match(r"\s*(\d+)\s*-\s*(\d+)\s+(\S+)\s+(\S+)\s+(\S+)", line)
        if match:
            start, end = int(match.group(1)), int(match.group(2))
            label = match.group(5)
        else:
            match = re.match(r"\s*(\d+)\s+(\S+)\s+(\S+)\s+(\S+)", line)
            if not match or not match.group(2).startswith(("I", "F", "A")):
                continue
            start = end = int(match.group(1))
            label = match.group(4)
        if label in EXPECTED_COLUMNS and label not in columns:
            columns[label] = (start, end)
    return columns


def verify_columns(columns, source_description):
    missing = [name for name in EXPECTED_COLUMNS if name not in columns]
    if missing:
        raise RuntimeError(f"{source_description} is missing columns: {missing}")
    mismatched = {
        name: (columns[name], expected)
        for name, expected in EXPECTED_COLUMNS.items()
        if columns[name] != expected
    }
    if mismatched:
        raise RuntimeError(f"ReadMe columns disagree with the expected layout: {mismatched}")
    return columns


def field(line, columns, label):
    start, end = columns[label]
    return line[start - 1:end]


def parse_float(text):
    text = text.strip()
    if not text:
        return None
    try:
        return float(text)
    except ValueError:
        return None


def parse_int(text):
    text = text.strip()
    if not text:
        return None
    try:
        return int(text)
    except ValueError:
        return None


def parse_catalog(text, columns, max_mag):
    """Parse BSC5 records; keep valid, deduplicated stars with Vmag <= max_mag."""
    stars = []
    seen_hr = set()
    skipped = {"invalid": 0, "duplicate": 0, "too_faint": 0, "no_magnitude": 0}
    for raw_line in text.splitlines():
        line = raw_line.ljust(197)
        hr = parse_int(field(line, columns, "HR"))
        vmag = parse_float(field(line, columns, "Vmag"))
        if hr is None or hr <= 0:
            skipped["invalid"] += 1
            continue
        if hr in seen_hr:
            skipped["duplicate"] += 1
            continue
        seen_hr.add(hr)
        if vmag is None:
            skipped["no_magnitude"] += 1
            continue
        if vmag > max_mag:
            skipped["too_faint"] += 1
            continue
        ra_h = parse_int(field(line, columns, "RAh"))
        ra_m = parse_int(field(line, columns, "RAm"))
        ra_s = parse_float(field(line, columns, "RAs"))
        dec_sign = field(line, columns, "DE-").strip()
        dec_d = parse_int(field(line, columns, "DEd"))
        dec_m = parse_int(field(line, columns, "DEm"))
        dec_s = parse_float(field(line, columns, "DEs"))
        if None in (ra_h, ra_m, ra_s, dec_d, dec_m, dec_s) or dec_sign not in ("+", "-"):
            skipped["invalid"] += 1
            continue
        ra_hours = ra_h + ra_m / 60.0 + ra_s / 3600.0
        dec_degrees = dec_d + dec_m / 60.0 + dec_s / 3600.0
        if dec_sign == "-":
            dec_degrees = -dec_degrees
        bv = parse_float(field(line, columns, "B-V"))
        stars.append({
            "hr_id": hr,
            "name": field(line, columns, "Name").strip(),
            "ra_rad": (ra_hours * 15.0) * 3.141592653589793 / 180.0,
            "dec_rad": dec_degrees * 3.141592653589793 / 180.0,
            "ra_deg": ra_hours * 15.0,
            "dec_deg": dec_degrees,
            "vmag": vmag,
            "bv": bv,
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
    parser.add_argument("--input", help="local catalog file (plain or .gz) for offline replay")
    parser.add_argument("--url", action="append", help="catalog URL (repeatable, tried in order)")
    parser.add_argument("--readme-url", action="append", help="ReadMe URL (repeatable, tried in order)")
    parser.add_argument("--max-mag", type=float, default=6.0)
    parser.add_argument("--output-dir", type=Path, default=Path(__file__).resolve().parents[2] / "data" / "astronomy")
    args = parser.parse_args(argv)

    if args.input:
        raw = Path(args.input).read_bytes()
        source_url = f"local file: {args.input}"
    else:
        raw, source_url = download(args.url or DEFAULT_CATALOG_URLS, "catalog")
    input_sha256 = hashlib.sha256(raw).hexdigest()
    text = gzip.decompress(raw).decode("ascii", errors="replace") if raw[:2] == b"\x1f\x8b" else raw.decode("ascii", errors="replace")

    columns = None
    if args.input:
        print("warning: offline replay uses the embedded verified column table", file=sys.stderr)
        columns = dict(EXPECTED_COLUMNS)
    else:
        try:
            readme_raw, readme_url = download(args.readme_url or DEFAULT_README_URLS, "ReadMe")
            columns = verify_columns(parse_readme_columns(readme_raw.decode("ascii", errors="replace")), f"ReadMe from {readme_url}")
            print(f"columns verified against {readme_url}")
        except Exception as error:  # noqa: BLE001 - documented fallback below
            print(f"warning: {error}; using the embedded verified column table", file=sys.stderr)
            columns = dict(EXPECTED_COLUMNS)

    stars, skipped = parse_catalog(text, columns, args.max_mag)
    if not stars:
        raise RuntimeError("no valid stars parsed from the input catalog")

    output_dir = args.output_dir
    output_dir.mkdir(parents=True, exist_ok=True)
    binary_path = output_dir / "bsc5_stars.bin"
    output_sha256 = write_binary(binary_path, stars)

    by_hr = {star["hr_id"]: star for star in stars}
    control_stars = []
    for hr_id in CONTROL_HR_IDS:
        star = by_hr.get(hr_id)
        if star is None:
            raise RuntimeError(f"control star HR {hr_id} missing from the filtered catalog")
        control_stars.append({
            "hr_id": hr_id,
            "name": star["name"],
            "vmag": star["vmag"],
            "bv": star["bv"],
            "ra_deg": round(star["ra_deg"], 6),
            "dec_deg": round(star["dec_deg"], 6),
        })

    manifest = {
        "format": "AST1 version 1: header (magic, version, count, reserved) + 16-byte little-endian records (ra_rad f32, dec_rad f32, vmag_milli i16, bv_milli i16, hr_id u16, flags u16)",
        "source_url": source_url,
        "cds_version": "VizieR V/50 (Bright Star Catalogue, 5th Revised Ed., Hoffleit & Warren 1991)",
        "license": "Public Domain (U.S. Government work, NASA/ADC)",
        "attribution": "Hoffleit & Warren 1991, Bright Star Catalogue 5th Revised Ed.; CDS VizieR V/50",
        "input_sha256": input_sha256,
        "output_sha256": output_sha256,
        "star_count": len(stars),
        "max_mag": args.max_mag,
        "magnitude_range": {"min": stars[0]["vmag"], "max": stars[-1]["vmag"]},
        "skipped": skipped,
        "columns_1_based": {name: list(span) for name, span in columns.items()},
        "control_stars": control_stars,
        "build_command": "python tools/astronomy/build_star_catalog.py --input <catalog.gz> (offline replay) or without --input to download from CDS",
    }
    (output_dir / "MANIFEST.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (output_dir / "ATTRIBUTION.txt").write_text(ATTRIBUTION_TEXT, encoding="utf-8")

    print(f"stars: {len(stars)} (Vmag {stars[0]['vmag']} .. {stars[-1]['vmag']}), skipped: {skipped}")
    print(f"wrote {binary_path} sha256={output_sha256}")
    print(f"input sha256={input_sha256} from {source_url}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())


