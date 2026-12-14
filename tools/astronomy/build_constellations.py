#!/usr/bin/env python3
"""Reproducible offline import of western constellations and artwork (IV-A/B).

Sources (both pinned, verified by hash):
- Stellarium sky culture ``western`` from ``Stellarium/stellarium-skycultures``
  at commit 2d80ce70984c14bba7da2d31a0f9b27e292861c9: constellation lines
  (HIP numbers), three-anchor image placements and the Johan Meuris
  illustrations. The culture license (western/description.md at that commit)
  is "Text and data: CC BY-SA; Illustrations: Free Art License"; we ship the
  derived data files under CC BY-SA 4.0 and the derived artwork under the
  Free Art License 1.3 (see work/astronomical-sky-iv-data.md for the audit,
  including the version-choice rationale under FAL article 9).
- HYG Database v4.1 ``hygdata_v41.csv`` (CC BY-SA 4.0, same input as
  build_star_catalog.py, SHA-256 d9f69fd8...): HIP -> HR mapping plus J2000
  positions of the few line/anchor stars that are absent from the runtime
  mag<=6 catalog.

Outputs (data/astronomy/):
    constellations.json            88 constellations + Big Dipper asterism
    constellations_kids.json       kids subset (20 ids)
    constellation_stars.bin        CST1: stars missing from hyg_stars.bin
    constellations/<IAU>.png       one grayscale artwork per constellation
                                   that has one (85 files, FAL 1.3)
    CONSTELLATIONS_MANIFEST.json   provenance, hashes, sizes, licenses
    CONSTELLATIONS_ATTRIBUTION.txt attribution (generated)
    CONSTELLATIONS_LICENSE.txt     per-file license scope (generated)

Artwork is shipped as individual textures (not an atlas): the layer loads
them lazily, only for constellations actually shown, and releases them
again; a single atlas would stay resident whole (measured in the manifest:
an all-256 atlas alone is ~3.9 MB ETC2+mips, and this build's caps are
higher). Transforms (all documented per FAL 1.3 art. 2.3): the source WebP
files are grayscale artwork on black; we take the single luminance channel
(verified per file), downscale with Lanczos only above the cap (kids
1024 px longest side, the rest 512 px by default -- i.e. native resolution
for nearly every tile, never upscaled), and write PNG. The drawing itself
is never repainted or retouched. The manifest additionally reports the
512/256 tier so the resolution trade-off stays a numbers decision.

Usage:
    python tools/astronomy/build_constellations.py [--western-dir DIR]
        [--hyg-csv FILE] [--runtime-bin data/astronomy/hyg_stars.bin]
        [--output-dir data/astronomy] [--cache-dir %TEMP%\\vlacky-iv-constellations-src]
        [--kids-cap 1024] [--rest-cap 512] [--no-art] [--fetch-fal-text]
"""

import argparse
import csv
import hashlib
import io
import json
import math
import os
import struct
import sys
import urllib.request
from pathlib import Path

from PIL import Image, ImageChops  # noqa: E402  (Pillow: already used by build_milky_way.py)

SKYCULTURES_REPO = "https://github.com/Stellarium/stellarium-skycultures"
PINNED_SHA = "2d80ce70984c14bba7da2d31a0f9b27e292861c9"
RAW_BASE = f"https://raw.githubusercontent.com/Stellarium/stellarium-skycultures/{PINNED_SHA}"
HYG_URL = "https://raw.githubusercontent.com/astronexus/HYG-Database/main/hyg/CURRENT/hygdata_v41.csv"
HYG_SHA256 = "d9f69fd86bbf90a4e4d52b4c5c53eacfa6dfc0bfdef85bfd94f095e0bebe4ebd"
FAL_URL = "https://artlibre.org/licence/lal/en/"

# Kids subset (~20 of the 22 candidates): Sco and Vul dropped -- see
# work/astronomical-sky-iv-data.md section 3 for the per-candidate table
# (Sco culminates ~7 deg at 49 N so its figure never completes; Vul's
# source stick figure has only two mag-4.4/4.7 stars).
KIDS_IDS = ["UMa", "UMi", "Leo", "Cnc", "Tau", "Ari", "Gem", "Cyg", "Aql",
            "Peg", "Del", "Dra", "Lep", "CMa", "CMi", "Psc", "Ori", "Cas",
            "Lyr", "And"]

# Czech constellation names. Source: cs.wikipedia.org "Seznam souhvězdí"
# (IAU name / Czech name table), fetched 2026-12-14 during the IV-A audit;
# the fetched page itself is build input only and is not shipped.
CZECH_NAMES = {
    "And": "Andromeda", "Ant": "Vývěva", "Aps": "Rajka", "Aql": "Orel",
    "Aqr": "Vodnář", "Ara": "Oltář", "Ari": "Beran", "Aur": "Vozka",
    "Boo": "Pastýř", "Cae": "Rydlo", "Cam": "Žirafa", "Cap": "Kozoroh",
    "Car": "Lodní kýl", "Cas": "Kasiopeja", "Cen": "Kentaur", "Cep": "Cefeus",
    "Cet": "Velryba", "Cha": "Chameleon", "Cir": "Kružítko", "CMa": "Velký pes",
    "CMi": "Malý pes", "Cnc": "Rak", "Col": "Holubice", "Com": "Vlasy Bereniky",
    "CrA": "Jižní koruna", "CrB": "Severní koruna", "Crt": "Pohár",
    "Cru": "Jižní kříž", "Crv": "Havran", "CVn": "Honící psi", "Cyg": "Labuť",
    "Del": "Delfín", "Dor": "Mečoun", "Dra": "Drak", "Equ": "Koníček",
    "Eri": "Eridanus", "For": "Pec", "Gem": "Blíženci", "Gru": "Jeřáb",
    "Her": "Herkules", "Hor": "Hodiny", "Hya": "Hydra", "Hyi": "Malý vodní had",
    "Ind": "Indián", "Lac": "Ještěrka", "Leo": "Lev", "Lep": "Zajíc",
    "Lib": "Váhy", "LMi": "Malý lev", "Lup": "Vlk", "Lyn": "Rys", "Lyr": "Lyra",
    "Men": "Tabulová hora", "Mic": "Mikroskop", "Mon": "Jednorožec",
    "Mus": "Moucha", "Nor": "Pravítko", "Oct": "Oktant", "Oph": "Hadonoš",
    "Ori": "Orion", "Pav": "Páv", "Peg": "Pegas", "Per": "Perseus",
    "Phe": "Fénix", "Pic": "Malíř", "Psc": "Ryby", "Pup": "Lodní záď",
    "PsA": "Jižní ryba", "Pyx": "Kompas", "Ret": "Síť", "Scl": "Sochař", "Sco": "Štír",
    "Sct": "Štít", "Ser": "Had", "Sex": "Sextant", "Sge": "Šíp",
    "Sgr": "Střelec", "Tau": "Býk", "Tel": "Dalekohled", "Tri": "Trojúhelník",
    "Tra": "Jižní trojúhelník", "Tuc": "Tukan", "UMa": "Velká medvědice",
    "UMi": "Malý medvěd", "Vel": "Plachty", "Vir": "Panna",
    "Vol": "Létající ryba", "Vul": "Lištička",
}

# Independent HIP -> HR control stars (verified against hygdata_v41.csv).
CONTROL_STARS = [
    ("Regulus", 49669, 3982), ("Betelgeuse", 27989, 2061),
    ("Rigel", 24436, 1713), ("Deneb", 102098, 7924), ("Vega", 91262, 7001),
    ("Altair", 97649, 7557), ("Polaris", 11767, 424), ("Sirius", 32349, 2491),
    ("Aldebaran", 21421, 1457), ("Dubhe", 54061, 4301),
]

BIG_DIPPER_ID = "AST western BDr"


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def download(url: str, dest: Path) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": "vlacky-constellations/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response:
        data = response.read()
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(data)
    return data


def fetch_cached(cache_dir: Path, rel: str) -> bytes:
    """Return cache_dir/rel, downloading it from the pinned SHA if absent."""
    dest = cache_dir / rel
    if dest.exists():
        return dest.read_bytes()
    return download(f"{RAW_BASE}/{rel}", dest)


def load_western(western_dir: Path | None, cache_dir: Path):
    """(index dict, {filename: bytes}, origin label) for the western culture."""
    if western_dir is not None:
        index_bytes = (western_dir / "index.json").read_bytes()
        origin = f"local dir: {western_dir}"
        illustrations = {}
        for path in sorted((western_dir / "illustrations").glob("*.webp")):
            illustrations[path.name] = path.read_bytes()
        return json.loads(index_bytes.decode("utf-8")), illustrations, origin, sha256_hex(index_bytes)
    index_bytes = fetch_cached(cache_dir, "western/index.json")
    index = json.loads(index_bytes.decode("utf-8"))
    illustrations = {}
    for entry in index["constellations"]:
        image = entry.get("image")
        if image:
            rel = "western/" + image["file"]
            illustrations[Path(image["file"]).name] = fetch_cached(cache_dir, rel)
    origin = f"{RAW_BASE}/western/index.json"
    return index, illustrations, origin, sha256_hex(index_bytes)


def load_hyg(hyg_csv: Path | None, cache_dir: Path):
    """(raw bytes, origin) with the pinned SHA-256 enforced either way."""
    if hyg_csv is not None:
        raw = hyg_csv.read_bytes()
        origin = f"local file: {hyg_csv}"
    else:
        dest = cache_dir / "hygdata_v41.csv"
        raw = dest.read_bytes() if dest.exists() else download(HYG_URL, dest)
        origin = HYG_URL
    digest = sha256_hex(raw)
    if digest != HYG_SHA256:
        raise RuntimeError(f"HYG input SHA-256 {digest} != pinned {HYG_SHA256} ({origin})")
    return raw, origin


def parse_hyg(raw: bytes) -> dict:
    """hip -> row dict for every HYG row that carries a HIP number."""
    text = raw.decode("utf-8", errors="replace")
    reader = csv.DictReader(io.StringIO(text))
    by_hip = {}
    for row in reader:
        hip_text = (row.get("hip") or "").strip()
        if hip_text:
            by_hip[int(hip_text)] = row
    return by_hip


def runtime_hr_set(runtime_bin: Path) -> set:
    """HR ids present in the shipped AST1 runtime catalog (truth source)."""
    data = runtime_bin.read_bytes()
    if data[:4] != b"AST1":
        raise RuntimeError(f"{runtime_bin} is not an AST1 catalog")
    count = struct.unpack_from("<I", data, 8)[0]
    hrs = set()
    for i in range(count):
        hr = struct.unpack_from("<H", data, 16 + i * 16 + 12)[0]
        if hr > 0:
            hrs.add(hr)
    return hrs


def collect_needed_hips(index: dict) -> set:
    needed = set()
    for entry in index["constellations"]:
        for line in entry.get("lines") or []:
            for token in line:
                if isinstance(token, int):
                    needed.add(token)
        image = entry.get("image")
        if image:
            for anchor in image["anchors"]:
                needed.add(int(anchor["hip"]))
    for asterism in index.get("asterisms") or []:
        if asterism.get("id") != BIG_DIPPER_ID:
            continue
        for line in asterism.get("lines") or []:
            for token in line:
                if isinstance(token, int):
                    needed.add(token)
    return needed


def build_star_table(index: dict, hyg: dict, runtime_hrs: set):
    """Return (per-hip resolution, extra-star records).

    Resolution maps hip -> hr id stored in the runtime catalogue (0 when the
    star lives in constellation_stars.bin instead). Extra records are the
    (hip, ra_rad, dec_rad) triples for constellation_stars.bin.
    """
    needed = collect_needed_hips(index)
    missing = sorted(hip for hip in needed if hip not in hyg)
    if missing:
        raise RuntimeError(f"{len(missing)} HIP stars absent from HYG: {missing[:20]}")
    for name, hip, hr in CONTROL_STARS:
        row = hyg.get(hip)
        got = int((row.get("hr") or "0").strip() or 0) if row else 0
        if row is None or got != hr or (row.get("proper") or "").strip() != name:
            raise RuntimeError(f"control star {name}: HIP {hip} -> HR {got} "
                               f"(expected {hr}), proper={row.get('proper') if row else None!r}")
    resolution = {}
    extras = []
    for hip in sorted(needed):
        row = hyg[hip]
        hr_text = (row.get("hr") or "").strip()
        hr = int(hr_text) if hr_text else 0
        if hr > 0 and hr in runtime_hrs:
            resolution[hip] = hr
        else:
            resolution[hip] = 0
            extras.append({
                "hip": hip,
                "ra_rad": float(row["ra"]) * (math.pi / 12.0),
                "dec_rad": math.radians(float(row["dec"])),
                "hr": hr, "proper": (row.get("proper") or "").strip(),
                "mag": float(row["mag"]) if (row.get("mag") or "").strip() else None,
            })
    return resolution, extras


def mipmapped_bytes(width: int, height: int, bits_per_pixel: float) -> int:
    """Theoretical VRAM/APK size of a mipmapped compressed texture."""
    total = 0.0
    w, h = width, height
    while True:
        total += w * h * bits_per_pixel / 8.0
        if w == 1 and h == 1:
            break
        w = max(1, (w + 1) // 2)
        h = max(1, (h + 1) // 2)
    return int(round(total))


def artwork_tiles(index: dict, illustrations: dict, kids_cap: int, rest_cap: int):
    """Per-constellation runtime artwork: ({iau: (png_bytes, (w, h))}, stats).

    Sources are grayscale artwork on black with lossy-WebP chroma noise
    (measured max channel difference 8/255 across the 85 files); the
    luminance channel becomes the tile, downscaled with Lanczos only when
    the source exceeds the cap (never upscaled). A file whose channels
    differ by more than the codec-noise tolerance aborts the build instead
    of silently desaturating real colour.
    """
    tiles = {}
    stats = {}
    for entry in index["constellations"]:
        image = entry.get("image")
        if not image:
            continue
        iau = entry["iau"]
        raw = illustrations[Path(image["file"]).name]
        source = Image.open(io.BytesIO(raw)).convert("RGB")
        red, green, blue = source.split()
        chroma = max(ImageChops.difference(red, green).getextrema()[1],
                     ImageChops.difference(red, blue).getextrema()[1],
                     ImageChops.difference(green, blue).getextrema()[1])
        if chroma > 16:
            raise RuntimeError(f"{iau}: source artwork channels differ by {chroma}/255; "
                               "luminance extraction would visibly change the drawing")
        tile = source.convert("L")
        cap = kids_cap if iau in KIDS_IDS else rest_cap
        if max(tile.size) > cap:
            scale = cap / float(max(tile.size))
            tile = tile.resize((max(1, round(tile.width * scale)),
                                max(1, round(tile.height * scale))), Image.LANCZOS)
        buffer = io.BytesIO()
        tile.save(buffer, format="PNG", optimize=True)
        data = buffer.getvalue()
        tiles[iau] = (data, tile.size)
        stats[iau] = {
            "source_file": image["file"], "source_bytes": len(raw),
            "source_sha256": sha256_hex(raw), "source_size": list(source.size),
            "runtime_size": list(tile.size), "png_bytes": len(data),
            "png_sha256": sha256_hex(data),
            "etc2_mipmapped_bytes": mipmapped_bytes(tile.width, tile.height, 4.0),
            "astc_bptc_mipmapped_bytes": mipmapped_bytes(tile.width, tile.height, 8.0),
        }
    return tiles, stats


def tier_totals(index: dict, illustrations: dict, kids_cap: int, rest_cap: int) -> dict:
    """Size accounting for one resolution tier (repo PNG / source WebP /
    ETC2 APK+VRAM / ASTC-BPTC APK+VRAM), split kids vs rest."""
    _, stats = artwork_tiles(index, illustrations, kids_cap, rest_cap)

    def rollup(keys):
        sel = [stats[k] for k in keys if k in stats]
        return {
            "count": len(sel),
            "source_webp_bytes": sum(s["source_bytes"] for s in sel),
            "repo_png_bytes": sum(s["png_bytes"] for s in sel),
            "etc2_mipmapped_bytes": sum(s["etc2_mipmapped_bytes"] for s in sel),
            "astc_bptc_mipmapped_bytes": sum(s["astc_bptc_mipmapped_bytes"] for s in sel),
        }

    kids = [e["iau"] for e in index["constellations"] if e["iau"] in KIDS_IDS]
    rest = [e["iau"] for e in index["constellations"] if e["iau"] not in KIDS_IDS]
    return {"kids_cap": kids_cap, "rest_cap": rest_cap,
            "kids": rollup(kids), "rest": rollup(rest), "total": rollup(kids + rest)}


def build_entry(entry: dict, resolution: dict, tiles: dict, is_asterism: bool) -> dict:
    """One runtime catalogue record (constellation or the Big Dipper)."""
    stars = []
    star_index = {}

    def intern(hip: int) -> int:
        if hip not in star_index:
            star_index[hip] = len(stars)
            stars.append({"hip": hip, "hr": resolution[hip]})
        return star_index[hip]

    segments = []
    for line in entry.get("lines") or []:
        thin = bool(line) and line[0] == "thin"
        hips = [token for token in line if isinstance(token, int)]
        for a, b in zip(hips, hips[1:]):
            segments.append({"a": intern(a), "b": intern(b), "thin": thin})
    art = None
    image = entry.get("image") if not is_asterism else None
    if image:
        anchor_stars = []
        anchor_uv = []
        size_w, size_h = float(image["size"][0]), float(image["size"][1])
        for anchor in image["anchors"]:
            anchor_stars.append(intern(int(anchor["hip"])))
            anchor_uv.append([anchor["pos"][0] / size_w, anchor["pos"][1] / size_h])
        iau = entry["iau"]
        if iau in tiles:
            _png_data, (tile_w, tile_h) = tiles[iau]
            art = {"file": f"constellations/{iau}.png", "size": [tile_w, tile_h],
                   "anchors_stars": anchor_stars, "anchor_uv": anchor_uv}
    common = entry.get("common_name") or {}
    record = {
        "id": entry["iau"] if not is_asterism else "BDr",
        "kind": "asterism" if is_asterism else "constellation",
        "name_lat": common.get("native") or ("Ursa Major" if is_asterism else entry["iau"]),
        "name_en": common.get("english", ""),
        "name_cs": CZECH_NAMES[entry["iau"]] if not is_asterism else "Velký vůz",
        "voice_key": "asterism.big_dipper" if is_asterism else f"constellation.{entry['iau'].lower()}",
        "fact_cs": "",
        "stars": stars,
        "lines": segments,
        "art": art,
    }
    if is_asterism:
        record["parent"] = "UMa"
    return record


ATTRIBUTION_TEXT = """Constellation data and artwork -- derived from Stellarium sky culture "western"
Source: Stellarium/stellarium-skycultures @ 2d80ce70984c14bba7da2d31a0f9b27e292861c9
https://github.com/Stellarium/stellarium-skycultures/tree/2d80ce70984c14bba7da2d31a0f9b27e292861c9/western

Lines, anchors and names (constellations.json, constellations_kids.json):
Stellarium team, distributed under CC BY-SA (culture license in
western/description.md: "Text and data: CC BY-SA"); this derived data file
is shipped under CC BY-SA 4.0. See CONSTELLATIONS_LICENSE.txt.

Star coordinates: HYG Database v4.1, David Nash / Astronomy Nexus
(CC BY-SA 4.0), same source as data/astronomy/hyg_stars.bin.

Illustrations (data/astronomy/constellations/*.png): Johan Meuris,
released under the Free Art License 1.3 (see LICENSE-FAL-1.3.txt).
Modifications made for this game (FAL art. 2.3): the grayscale artwork was
taken from the source WebP files, downscaled with Lanczos where it exceeded
the per-tier cap (kids 1024 px / rest 512 px longest side, never upscaled),
and re-encoded as PNG; the drawing itself was not altered.
Modified for the Vláčky game by Radim Dvorak (FAL art. 2.2):
luminance extraction, optional Lanczos downscale to the tier cap,
PNG re-encode. Originals:
https://github.com/Stellarium/stellarium-skycultures/tree/2d80ce70984c14bba7da2d31a0f9b27e292861c9/western/illustrations
Author page: https://johanmeuris.eu/work/stellarium-constellation-art/

The game code in this repository remains MIT-licensed (see LICENSE at the
repository root); the licenses above apply only to the data/artwork files
named here.
"""

LICENSE_SCOPE_TEXT = """DATA LICENSE SCOPE -- constellation catalog and artwork (Etapa IV-A/B)

CC BY-SA 4.0 applies to the derived data files in this folder:
  constellations.json, constellations_kids.json, constellation_stars.bin
(lines, anchors and names from the Stellarium "western" sky culture,
"Text and data: CC BY-SA" per western/description.md at the pinned commit;
star coordinates from HYG Database v4.1, CC BY-SA 4.0 as for
hyg_stars.bin, whose full license text is in LICENSE in this folder).

Free Art License 1.3 applies to the derived artwork files:
  constellations/*.png
(illustrations by Johan Meuris for Stellarium; full license text in
LICENSE-FAL-1.3.txt in this folder, unmodified. Modifications: luminance
extraction, optional Lanczos downscale to the tier cap, PNG re-encode;
see CONSTELLATIONS_ATTRIBUTION.txt.)

The game code in this repository remains licensed under the MIT License.
"""


def write_cst_bin(path: Path, extras: list) -> str:
    """CST1: header (magic, version=1, count, reserved) + 12-byte records
    (u32 hip, f32 ra_rad, f32 dec_rad), sorted by HIP. Same J2000 unit
    conventions as hyg_stars.bin records."""
    payload = bytearray()
    payload += struct.pack("<4sIII", b"CST1", 1, len(extras), 0)
    for star in sorted(extras, key=lambda s: s["hip"]):
        payload += struct.pack("<Iff", star["hip"], star["ra_rad"], star["dec_rad"])
    path.write_bytes(bytes(payload))
    return sha256_hex(bytes(payload))


def ensure_fal_text(path: Path, fetch: bool) -> None:
    """The shipped FAL 1.3 text: keep the committed copy verbatim; only the
    explicit --fetch-fal-text flag (fresh output dir) downloads it."""
    if path.exists():
        head = path.read_text(encoding="utf-8", errors="replace")[:400]
        if "Free Art License 1.3" not in head:
            raise RuntimeError(f"{path} does not look like the FAL 1.3 text; refusing to overwrite")
        return
    if not fetch:
        raise RuntimeError(f"{path} missing; run once with --fetch-fal-text (online) "
                           "to install the verbatim FAL 1.3 text")
    import html as html_module
    import re as re_module
    request = urllib.request.Request(FAL_URL, headers={"User-Agent": "vlacky-constellations/1.0"})
    page = urllib.request.urlopen(request, timeout=120).read().decode("utf-8", "replace")
    page = re_module.sub(r"<script.*?</script>", "", page, flags=re_module.S)
    page = re_module.sub(r"<style.*?</style>", "", page, flags=re_module.S)
    page = re_module.sub(r"</(p|h1|h2|h3|li|div)>", "\n", page)
    page = re_module.sub(r"<br\s*/?>", "\n", page)
    text = html_module.unescape(re_module.sub(r"<[^>]+>", " ", page))
    lines = [re_module.sub(r"\s+", " ", line).strip() for line in text.splitlines()]
    nonempty = [line for line in lines if line]
    # License proper: from its heading (the line just before "Preamble")
    # through article 11, just before the page's USER GUIDE section.
    preamble_at = nonempty.index("Preamble")
    start = preamble_at - 1
    end = next((i for i, line in enumerate(nonempty) if line.startswith("USER GUIDE")),
               len(nonempty))
    body = "\n".join(nonempty[start:end])
    if not body.startswith("Free Art License 1.3"):
        raise RuntimeError("extracted FAL text does not start with the license heading; refusing to ship it")
    path.write_text(body + "\n", encoding="utf-8")


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--western-dir", type=Path,
                        help="local western/ culture dir for offline replay (default: download at pinned SHA)")
    parser.add_argument("--hyg-csv", type=Path,
                        help="local hygdata_v41.csv for offline replay (SHA-256 enforced)")
    parser.add_argument("--runtime-bin", type=Path,
                        default=Path(__file__).resolve().parents[2] / "data" / "astronomy" / "hyg_stars.bin",
                        help="shipped AST1 catalog whose HR set decides runtime vs extra stars")
    parser.add_argument("--output-dir", type=Path,
                        default=Path(__file__).resolve().parents[2] / "data" / "astronomy")
    parser.add_argument("--cache-dir", type=Path,
                        default=Path(os.environ.get("TEMP", ".")) / "vlacky-iv-constellations-src",
                        help="scratch dir for downloaded sources (never shipped)")
    parser.add_argument("--kids-cap", type=int, default=1024,
                        help="longest-side cap for kids artwork px (default 1024 = native)")
    parser.add_argument("--rest-cap", type=int, default=512,
                        help="longest-side cap for remaining artwork px (default 512)")
    parser.add_argument("--no-art", action="store_true",
                        help="skip artwork files (lines-only build; art fields stay null)")
    parser.add_argument("--fetch-fal-text", action="store_true",
                        help="download LICENSE-FAL-1.3.txt if the output dir lacks it")
    args = parser.parse_args(argv)

    index, illustrations, western_origin, index_sha256 = load_western(args.western_dir, args.cache_dir)
    constellations = index["constellations"]
    if len(constellations) != 88:
        raise RuntimeError(f"western culture holds {len(constellations)} constellations, expected 88")
    iau_ids = [e["iau"] for e in constellations]
    if len(set(iau_ids)) != 88 or set(iau_ids) != set(CZECH_NAMES):
        raise RuntimeError("IAU id set in index.json differs from the Czech-name table (88 expected)")
    if not set(KIDS_IDS) <= set(iau_ids):
        raise RuntimeError("kids subset contains an unknown IAU id")
    dipper = next((a for a in index.get("asterisms") or [] if a.get("id") == BIG_DIPPER_ID), None)
    if dipper is None:
        raise RuntimeError(f"Big Dipper asterism {BIG_DIPPER_ID} not found in index.json")

    hyg_raw, hyg_origin = load_hyg(args.hyg_csv, args.cache_dir)
    hyg = parse_hyg(hyg_raw)
    resolution, extras = build_star_table(index, hyg, runtime_hr_set(args.runtime_bin))

    tiles, tile_stats = ({}, {})
    if not args.no_art:
        tiles, tile_stats = artwork_tiles(index, illustrations, args.kids_cap, args.rest_cap)

    out = args.output_dir
    art_dir = out / "constellations"
    out.mkdir(parents=True, exist_ok=True)
    if tiles:
        art_dir.mkdir(parents=True, exist_ok=True)
        for iau, (png_data, _size) in tiles.items():
            (art_dir / f"{iau}.png").write_bytes(png_data)

    records = [build_entry(e, resolution, tiles, False) for e in constellations]
    dipper_record = build_entry(dipper, resolution, tiles, True)
    # Without artwork every art field stays null (lines-only build).
    if args.no_art:
        for record in records:
            record["art"] = None

    catalog = {
        "format": "VLACKY_CONSTELLATIONS_V1 version 1: constellations[] {id IAU, kind, name_lat/name_en/name_cs, voice_key, fact_cs, stars[{hip,hr}], lines[{a,b,thin}] index pairs into stars, art null|{file,size,anchors_stars,anchor_uv}}; asterisms[] likewise (BDr = Big Dipper inside UMa)",
        "version": 1,
        "source": "Stellarium sky culture western (Stellarium/stellarium-skycultures)",
        "source_commit": PINNED_SHA,
        "source_url": f"{SKYCULTURES_REPO}/tree/{PINNED_SHA}/western",
        "source_origin": western_origin,
        "index_sha256": index_sha256,
        "hyg": {"source": "HYG Database v4.1 (hygdata_v41.csv)", "origin": hyg_origin,
                "sha256": HYG_SHA256, "license": "CC BY-SA 4.0 (coordinates)"},
        "license_data": "CC BY-SA 4.0 (derived data files only; game code MIT)",
        "license_art": None if args.no_art else "Free Art License 1.3 (constellations/*.png only; game code MIT)",
        "constellations": records,
        "asterisms": [dipper_record],
    }
    catalog_path = out / "constellations.json"
    catalog_path.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    kids_doc = {
        "format": "Kids subset of constellations.json (Etapa IV): ids in display/preference order",
        "source_commit": PINNED_SHA,
        "kids": list(KIDS_IDS),
        "dropped_from_candidates": ["Sco", "Vul"],
        "rationale": "See work/astronomical-sky-iv-data.md section 3 (recognizability, 49N visibility, seasons).",
    }
    kids_path = out / "constellations_kids.json"
    kids_path.write_text(json.dumps(kids_doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    cst_path = out / "constellation_stars.bin"
    cst_sha = write_cst_bin(cst_path, extras)

    # --no-art builds skip the artwork encode entirely (review P1 #4):
    # tier accounting must not depend on illustration files then.
    tiers = {} if args.no_art else {
        "A_kids1024_rest512": tier_totals(index, illustrations, args.kids_cap, args.rest_cap),
        "B_kids512_rest256": tier_totals(index, illustrations, 512, 256),
    }
    total_segments = sum(len(r["lines"]) for r in records) + len(dipper_record["lines"])

    manifest = {
        "format": "VLACKY_CONSTELLATIONS_V1 (see constellations.json) + CST1 constellation_stars.bin (header magic, version=1, count, reserved; records u32 hip, f32 ra_rad, f32 dec_rad) + per-constellation PNG artwork",
        "source": "Stellarium sky culture western @ pinned commit; HYG v4.1 for HIP->HR and missing-star coordinates",
        "source_commit": PINNED_SHA,
        "source_origin": western_origin,
        "index_sha256": index_sha256,
        "hyg": {"origin": hyg_origin, "sha256": HYG_SHA256,
                "license": "CC BY-SA 4.0"},
        "license_data": "CC BY-SA 4.0 (constellations.json, constellations_kids.json, constellation_stars.bin; game code MIT)",
        "license_art": None if args.no_art else "Free Art License 1.3 (constellations/*.png by Johan Meuris; full text LICENSE-FAL-1.3.txt; game code MIT)",
        "attribution": "Stellarium team (western culture data); Johan Meuris (illustrations); David Nash / Astronomy Nexus (HYG coordinates)",
        "counts": {
            "constellations": len(records),
            "asterisms": 1,
            "with_artwork": len(tiles),
            "without_artwork": [r["id"] for r in records if r["art"] is None],
            "unique_stars_referenced": len(resolution),
            "extra_stars_bin": len(extras),
            "line_segments": total_segments,
            "kids": len(KIDS_IDS),
        },
        "extra_stars": [{"hip": s["hip"], "hr": s["hr"], "proper": s["proper"], "mag": s["mag"]} for s in extras],
        "control_stars_hip_to_hr": [{"name": n, "hip": h, "hr": r} for n, h, r in CONTROL_STARS],
        "outputs": {
            "constellations.json": {"sha256": sha256_hex(catalog_path.read_bytes()),
                                    "bytes": catalog_path.stat().st_size},
            "constellations_kids.json": {"sha256": sha256_hex(kids_path.read_bytes()),
                                         "bytes": kids_path.stat().st_size},
            "constellation_stars.bin": {"sha256": cst_sha, "bytes": cst_path.stat().st_size},
        },
        "artwork": {
            "tiers": tiers,
            "chosen_tier": "A_kids1024_rest512" if (args.kids_cap, args.rest_cap) == (1024, 512) else "custom",
            "chosen_caps": {"kids": args.kids_cap, "rest": args.rest_cap},
            "transform": "luminance channel of grayscale source WebP; Lanczos downscale only above cap; PNG optimize; no redraw, no upscale",
            "per_constellation": tile_stats,
        },
        "build_command": "python tools/astronomy/build_constellations.py --western-dir <western> --hyg-csv <hygdata_v41.csv> (offline replay) or without args to download at the pinned SHA/SHA-256",
    }
    (out / "CONSTELLATIONS_MANIFEST.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (out / "CONSTELLATIONS_ATTRIBUTION.txt").write_text(ATTRIBUTION_TEXT, encoding="utf-8")
    (out / "CONSTELLATIONS_LICENSE.txt").write_text(LICENSE_SCOPE_TEXT, encoding="utf-8")
    if not args.no_art:
        ensure_fal_text(out / "LICENSE-FAL-1.3.txt", args.fetch_fal_text)

    print(f"constellations: {len(records)} (+1 asterism BDr), segments: {total_segments}, "
          f"referenced stars: {len(resolution)}, extra bin stars: {len(extras)} "
          f"({[s['hip'] for s in extras]})")
    if tiers:
        print(f"artwork files: {len(tiles)}, repo PNG total: "
              f"{tiers['A_kids1024_rest512']['total']['repo_png_bytes']} B (tier A), "
              f"{tiers['B_kids512_rest256']['total']['repo_png_bytes']} B (tier B)")
    else:
        print("artwork files: 0 (--no-art build)")
    print(f"wrote {catalog_path} sha256={manifest['outputs']['constellations.json']['sha256']}")
    print(f"index sha256={index_sha256} from {western_origin}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
