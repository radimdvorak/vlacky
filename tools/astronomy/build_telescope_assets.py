#!/usr/bin/env python3
"""Reproducible telescope textures for Astronomical Sky IV-E1.

Sources (fixed URLs; downloaded only into the scratch dir, never shipped):
- Planet maps: Solar System Scope (INOVE) "Solar Textures" 2k downloads
  (Mercury, Venus atmosphere, Mars, Jupiter, Saturn, Uranus, Neptune)
  and the Saturn ring alpha strip. The textures page states:
  "Distributed under Attribution 4.0 International license: You may
  use, adapt, and share these textures for any purpose, even
  commercially" with a link to
  https://creativecommons.org/licenses/by/4.0/ (verified 2026-12-19).
- Moon map: NASA SVS CGI Moon Kit (SVS 4720) lroc_color_poles_2k.tif
  (2019 color map, LROC/LOLA, U.S. Government work, public domain;
  credit NASA's Scientific Visualization Studio). The shipped
  moon_surface_512.png derives from the 1k sibling of the same file.

Only technical transforms are applied (no AI, no retouching): cyclic
(Lanczos) downscale for the equirectangular planet/Moon maps so the
u=0/u=1 seam stays continuous, and a Lanczos resize of the radial ring
strip. Outputs (sRGB PNG) go to data/astronomy/telescope/:

    mercury.png 512x256, venus.png / mars.png / jupiter.png /
    saturn.png 1024x512, saturn_ring.png 1024x64 (RGBA radial strip),
    moon.png 2048x1024, TELESCOPE_MANIFEST.json (provenance, SHA-256 of
    every input and output, theoretical ETC2/BPTC mipmapped sizes).

Usage:
    python tools/astronomy/build_telescope_assets.py
        [--src-dir %TEMP%\\vlacky-ive1-src] [--output-dir data/astronomy/telescope]

Godot import settings (data/astronomy/telescope/*.png.import, checked
in): VRAM compression + mipmaps like the other telescope textures,
EXCEPT uranus.png, which stays lossless (compress/mode=0) WITHOUT
mipmaps: ETC2/BPTC visibly bands its near-uniform aqua gradient
(concentric block rings at the pole in the detail view), and with
mipmaps the longitude seam and the pole, which faces the Earth,
show as a thin line and a dark dot. Neptune's gradient survives
compression cleanly.
"""

import argparse
import hashlib
import json
import os
import sys
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

SSS_BASE = "https://www.solarsystemscope.com/textures/download/"
SVS_MOON_URL = ("https://svs.gsfc.nasa.gov/vis/a000000/a004700/a004720/"
                "lroc_color_poles_2k.tif")

# output file -> (source URL, source file name in scratch, width, height)
PLANET_SOURCES = {
    "mercury.png": (SSS_BASE + "2k_mercury.jpg", "2k_mercury.jpg", 512, 256),
    "venus.png": (SSS_BASE + "2k_venus_atmosphere.jpg",
                  "2k_venus_atmosphere.jpg", 1024, 512),
    "mars.png": (SSS_BASE + "2k_mars.jpg", "2k_mars.jpg", 1024, 512),
    "jupiter.png": (SSS_BASE + "2k_jupiter.jpg", "2k_jupiter.jpg", 1024, 512),
    "saturn.png": (SSS_BASE + "2k_saturn.jpg", "2k_saturn.jpg", 1024, 512),
    "uranus.png": (SSS_BASE + "2k_uranus.jpg", "2k_uranus.jpg", 512, 256),
    "neptune.png": (SSS_BASE + "2k_neptune.jpg", "2k_neptune.jpg", 512, 256),
}
RING_SOURCE = (SSS_BASE + "2k_saturn_ring_alpha.png",
               "2k_saturn_ring_alpha.png", 1024, 64)
MOON_SOURCE = (SVS_MOON_URL, "lroc_color_poles_2k.tif", 2048, 1024)


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def download(url: str, dest: Path) -> bytes:
    request = urllib.request.Request(
        url, headers={"User-Agent": "vlacky-telescope-assets/1.0"})
    with urllib.request.urlopen(request, timeout=300) as response:
        data = response.read()
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(data)
    return data


def source_bytes(url: str, dest: Path, local: Path | None) -> tuple[bytes, str]:
    """Return (bytes, origin); --local replay file wins over download."""
    if local is not None and local.exists():
        return local.read_bytes(), f"local file: {local.name}"
    if dest.exists() and dest.stat().st_size > 0:
        return dest.read_bytes(), f"cached scratch file: {dest.name}"
    return download(url, dest), url


def mipmapped_bytes(width: int, height: int, bits_per_pixel: float) -> int:
    """Theoretical VRAM of a mipmapped compressed texture (sum of all
    mip levels; the same chain Godot imports for ETC2/BPTC)."""
    total = 0.0
    w, h = width, height
    while True:
        total += w * h * bits_per_pixel / 8.0
        if w == 1 and h == 1:
            break
        w = max(1, (w + 1) // 2)
        h = max(1, (h + 1) // 2)
    return int(round(total))


def cyclic_resize(image: Image.Image, out_w: int, out_h: int) -> Image.Image:
    """Lanczos resize with horizontal wrap padding so texels near the
    u=0/u=1 seam blend with the opposite edge exactly like interior
    texels (same approach as build_milky_way.py)."""
    arr = np.asarray(image)
    pad = 64
    if arr.ndim == 3:
        padded = np.pad(arr, ((0, 0), (pad, pad), (0, 0)), mode="wrap")
    else:
        padded = np.pad(arr, ((0, 0), (pad, pad)), mode="wrap")
    scale_x = out_w / float(image.width)
    big = Image.fromarray(padded).resize(
        (int(round(padded.shape[1] * scale_x)), out_h), Image.LANCZOS)
    start = int(round(pad * scale_x))
    return big.crop((start, 0, start + out_w, out_h))


def load_rgb8(path: Path) -> Image.Image:
    """Load an image as 8-bit RGB (16-bit TIFFs are scaled down)."""
    image = Image.open(path)
    if image.mode in ("I;16", "I;16B", "I;16L", "I"):
        arr = np.asarray(image).astype(np.float32)
        arr = np.clip(arr / 257.0, 0, 255).astype(np.uint8)
        return Image.fromarray(arr, mode="L").convert("RGB")
    return image.convert("RGB")


def ring_landmarks(image: Image.Image) -> dict:
    """Measured radial landmarks of the source ring strip (middle row):
    first/last u with alpha > 0 and the Cassini dip (deepest alpha
    minimum between the B-ring peak and the A ring)."""
    arr = np.asarray(image.convert("RGBA"))
    mid = arr[arr.shape[0] // 2, :, 3].astype(int)
    nz = [i for i, a in enumerate(mid) if a > 0]
    width = arr.shape[1]
    # B peak = strong maximum in the first 60 %; Cassini dip = smoothed
    # minimum shortly after it (the right-edge falloff past the A ring
    # is excluded by the search window).
    kernel = np.ones(31) / 31.0
    smooth = np.convolve(mid.astype(float), kernel, mode="same")
    peak = int(np.argmax(smooth[: int(width * 0.6)]))
    lo = peak + 32
    hi = min(width - 32, peak + int(width * 0.35))
    dip = lo + int(np.argmin(smooth[lo:hi]))
    return {
        "alpha_first_u": round(nz[0] / width, 4) if nz else None,
        "alpha_last_u": round(nz[-1] / width, 4) if nz else None,
        "cassini_dip_u": round(dip / width, 4),
        "note": ("Source strip rows are constant (radial profile only). "
                 "The strip's absolute radius offset is not documented by "
                 "Solar System Scope; mapping alpha-start u to 1.239 R_eq "
                 "(C-ring inner edge) and u=1 to 2.269 R_eq (A-ring outer "
                 "edge, 136775 km) places the Cassini dip at ~1.93 R_eq "
                 "vs the true 1.95 R_eq -- the renderer task should treat "
                 "this as the starting calibration."),
    }


def build_entry(out_path: Path, url: str, origin: str, raw: bytes,
                src_size: tuple[int, int], width: int, height: int,
                license_name: str) -> dict:
    data = out_path.read_bytes()
    return {
        "file": out_path.name,
        "source_url": url,
        "input_origin": origin,
        "input_bytes": len(raw),
        "input_sha256": sha256_hex(raw),
        "input_size": list(src_size),
        "width": width,
        "height": height,
        "png_bytes": len(data),
        "png_sha256": sha256_hex(data),
        "etc2_mipmapped_bytes_theoretical": mipmapped_bytes(width, height, 4.0),
        "bptc_mipmapped_bytes_theoretical": mipmapped_bytes(width, height, 8.0),
        "license": license_name,
    }


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--src-dir", type=Path,
                        default=Path(os.environ.get("TEMP", ".")) / "vlacky-ive1-src",
                        help="scratch dir for downloaded sources (never shipped)")
    parser.add_argument("--local-dir", type=Path, default=None,
                        help="directory with already-downloaded sources for offline replay")
    parser.add_argument("--output-dir", type=Path,
                        default=Path(__file__).resolve().parents[2]
                        / "data" / "astronomy" / "telescope")
    args = parser.parse_args(argv)
    src_dir: Path = args.src_dir
    out_dir: Path = args.output_dir
    out_dir.mkdir(parents=True, exist_ok=True)
    sss_license = "CC BY 4.0 (Solar System Scope / INOVE)"
    entries = []

    for out_name, (url, src_name, width, height) in PLANET_SOURCES.items():
        dest = src_dir / src_name
        local = (args.local_dir / src_name) if args.local_dir else None
        raw, origin = source_bytes(url, dest, local)
        source = load_rgb8(dest if local is None or not local.exists() else local)
        resized = cyclic_resize(source, width, height)
        out_path = out_dir / out_name
        resized.save(out_path)
        entry = build_entry(out_path, url, origin, raw, source.size,
                            width, height, sss_license)
        entries.append(entry)
        print(f"{out_name}: {source.size} -> {width}x{height}, "
              f"png={entry['png_bytes']} B, ETC2+mips~{entry['etc2_mipmapped_bytes_theoretical']} B")

    # Saturn ring: radial RGBA strip (no cyclic wrap -- u is radius).
    url, src_name, width, height = RING_SOURCE
    dest = src_dir / src_name
    local = (args.local_dir / src_name) if args.local_dir else None
    raw, origin = source_bytes(url, dest, local)
    ring_source = Image.open(dest if local is None or not local.exists() else local).convert("RGBA")
    landmarks = ring_landmarks(ring_source)
    ring_resized = ring_source.resize((width, height), Image.LANCZOS)
    ring_path = out_dir / "saturn_ring.png"
    ring_resized.save(ring_path)
    entry = build_entry(ring_path, url, origin, raw, ring_source.size,
                        width, height, sss_license)
    entry["ring_landmarks_source"] = landmarks
    entries.append(entry)
    print(f"saturn_ring.png: {ring_source.size} -> {width}x{height}, "
          f"png={entry['png_bytes']} B, landmarks={landmarks}")

    # Moon: SVS 4720 2k poles TIFF, re-encoded to PNG at native size.
    url, src_name, width, height = MOON_SOURCE
    dest = src_dir / src_name
    local = (args.local_dir / src_name) if args.local_dir else None
    raw, origin = source_bytes(url, dest, local)
    moon_source = load_rgb8(dest if local is None or not local.exists() else local)
    moon_resized = cyclic_resize(moon_source, width, height) \
        if moon_source.size != (width, height) else moon_source
    moon_path = out_dir / "moon.png"
    moon_resized.save(moon_path)
    entry = build_entry(moon_path, url, origin, raw, moon_source.size,
                        width, height,
                        "Public Domain (U.S. Government Work, NASA SVS 4720)")
    entries.append(entry)
    print(f"moon.png: {moon_source.size} -> {width}x{height}, png={entry['png_bytes']} B")

    total_png = sum(e["png_bytes"] for e in entries)
    total_etc2 = sum(e["etc2_mipmapped_bytes_theoretical"] for e in entries)
    total_bptc = sum(e["bptc_mipmapped_bytes_theoretical"] for e in entries)
    manifest = {
        "format": "Derived sRGB PNG textures (telescope only, lazy-loaded by the renderer task)",
        "planet_sources": "Solar System Scope (INOVE) Solar Textures, 2k downloads (equirectangular)",
        "planet_license": "CC BY 4.0 -- textures page: 'Distributed under Attribution 4.0 International license: You may use, adapt, and share these textures for any purpose, even commercially.' (https://www.solarsystemscope.com/textures/, link https://creativecommons.org/licenses/by/4.0/, verified 2026-12-19)",
        "moon_source": "NASA SVS CGI Moon Kit (SVS 4720), lroc_color_poles_2k.tif (2019 color map; LROC/LOLA)",
        "moon_license": "Public Domain (U.S. Government Work); credit NASA's Scientific Visualization Studio (SVS 4720 credits block)",
        "processing": "Technical transforms only, no AI: cyclic Lanczos downscale for equirectangular maps (seam-safe), Lanczos resize of the ring strip; Moon re-encoded at native 2048x1024. No retouching, no upscaling.",
        "orientation_note": "Maps are shipped as supplied by the sources (same prime-meridian centring); absolute rotation phase calibration against planet_disc.gd pole/axis angles is the telescope renderer task (IV-E2).",
        "files": entries,
        "totals": {
            "repo_png_bytes": total_png,
            "etc2_mipmapped_bytes_theoretical": total_etc2,
            "bptc_mipmapped_bytes_theoretical": total_bptc,
            "note": "ETC2/BPTC figures are theoretical mipmapped sizes (4/3 area factor); the shipped APK carries the Godot-imported form of each texture only (see work/astronomical-sky-iv-telescope.md export check).",
        },
        "build_command": "python tools/astronomy/build_telescope_assets.py (sources cached in %TEMP%\\vlacky-ive1-src) or --local-dir <dir> for offline replay",
    }
    manifest_path = out_dir / "TELESCOPE_MANIFEST.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
                             encoding="utf-8")
    print(f"totals: repo PNG {total_png} B, ETC2+mips~{total_etc2} B, BPTC+mips~{total_bptc} B")
    print(f"wrote {manifest_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
