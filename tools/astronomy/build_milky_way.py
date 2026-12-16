#!/usr/bin/env python3
"""Reproducible build of the Milky Way texture from NASA SVS 4851.

Source: NASA Deep Star Maps 2020 (SVS 4851), the purely galactic layer
without the bright Hipparcos/Tycho star layer:
milkyway_2020_4k_gal.exr (4096x2048 HDR EXR, galactic equirectangular,
centred on l=0 deg, l increasing left, b=+90 deg at the top). The map was
updated 2021-01-04 with the exact Hipparcos/Gaia ICRS -> Galactic
transformation. U.S. Government Work, public domain; credits Ernie
Wright, Laurence Schuler and Ian Jones (NASA/GSFC Scientific
Visualization Studio), Gaia DR2 data ESA/Gaia/DPAC.

The script downloads the EXR (or replays offline from ``--input``),
verifies SHA-256 of the input and of every output, stylizes the map for
the calm storybook night sky of the game and writes:

    data/astronomy/milky_way.png            chosen resolution (default 2048x1024)
    data/astronomy/MILKY_WAY_MANIFEST.json  provenance, hashes, measurements

Candidates at 1024x512, 2048x1024 and 4096x2048 are written to
``%TEMP%\\vlacky-asky3-mw-res\\`` for the resolution comparison; the source
EXR is only ever stored there, never in the repository. Requires OpenCV
with OpenEXR support (``OPENCV_IO_ENABLE_OPENEXR=1``), NumPy and Pillow.

Processing (all horizontal filters are cyclic, so the u=0/u=1 seam is
seamless; see ``cyclic_gaussian_blur`` / ``cyclic_resize``):

1. Isolated point-star spikes are capped at a multiple of a Gaussian
   blurred copy of the map, then blended toward a wider Gaussian blur
   (multiscale silky smoothing) so faint Gaia point sources no longer
   read as sandy grain on the dark sky. Extended structure (the
   irregular star band, the dark Great Rift dust lanes in Cygnus /
   Aquila, dark nebulae toward Sagittarius and Cassiopeia) survives:
   the blurs are a few source pixels (a few tenths of a degree), far
   below the degree-scale dust lanes, and follow the diffuse band.
2. A low background floor is subtracted (off-plane noise and the
   faintest point sources fall to black), then a smooth latitude
   envelope keeps |b| <= 24 deg at full strength and falls to exactly
   0 by |b| = 48 deg, with soft circular windows around the LMC
   (l = 280.5 deg, b = -32.9 deg) and the SMC (l = 302.8 deg,
   b = -44.3 deg) so both Clouds stay inside the band. Pixels at
   |b| >= 48 deg are forced to strict RGB 0 in the shipped PNG, so the
   band mesh edge at |b| = 55 deg can never draw a hard step.
3. A calm hue-preserving filmic rolloff (1 - exp(-gain * L)) / L
   exposure curve and a partial desaturation toward luminance give
   the muted silver-cream band: no exaggerated purple/blue nebulae
   and no burnt-white galactic core.
4. sRGB encoding; candidates are downscaled with cyclic wrap padding
   and re-zeroed beyond |b| = 48 deg after quantization.

Usage:
    python tools/astronomy/build_milky_way.py [--input <milkyway_2020_4k_gal.exr>]
        [--url <EXR URL>] [--width 2048] [--output-dir data/astronomy]
        [--candidates-dir %TEMP%\\vlacky-asky3-mw-res]
"""

import argparse
import hashlib
import json
import os
import sys
import urllib.request
from pathlib import Path

# Must be set before OpenCV is imported, or imread() refuses EXR files.
os.environ.setdefault("OPENCV_IO_ENABLE_OPENEXR", "1")

import cv2  # noqa: E402
import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

SOURCE_URL = "https://svs.gsfc.nasa.gov/vis/a000000/a004800/a004851/milkyway_2020_4k_gal.exr"
SOURCE_FILE = "milkyway_2020_4k_gal.exr"
CANDIDATE_WIDTHS = [1024, 2048, 4096]
DEFAULT_WIDTH = 2048

# --- Stylization parameters (linear source units, source is 0..~1) ---
SPIKE_SIGMA = 2.0        # px at source resolution for the diffuse reference
SPIKE_CAP_FACTOR = 1.7   # spike ceiling = factor * blurred + epsilon
SPIKE_CAP_EPSILON = 0.005
SMOOTH_SIGMA = 2.4       # px at source resolution for the silky diffuse blend
SMOOTH_BLEND = 0.65      # weight of the wide blur in the multiscale smoothing
SOFT_SIGMA = 0.9         # gentle final smoothing of the capped spikes
BACKGROUND_FLOOR = 0.012  # subtracted off-plane noise floor (true black below)
ENVELOPE_FULL_DEG = 24.0  # |b| up to here keeps the full natural structure
ENVELOPE_ZERO_DEG = 48.0  # |b| from here on is exactly 0 (strict RGB black)
# Soft circular windows keeping the Magellanic Clouds alive inside the
# latitude envelope: (l_deg, b_deg, full_radius_deg, zero_radius_deg).
CLOUD_WINDOWS = [
    (280.5, -32.9, 4.5, 9.0),   # LMC
    # The SMC window reaches exactly 0 before |b| = 48 deg on its
    # meridian (centre -44.3 deg + 3.5 deg), so the strict zero rows
    # beyond the envelope can never clip a still-lit window edge.
    (302.8, -44.3, 1.2, 3.5),   # SMC
]
FILMIC_GAIN = 1.3        # calm exposure of the 1-exp(-gain*L) rolloff
SATURATION = 0.50        # fraction of chroma kept (rest -> luminance grey)


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def download(urls, dest: Path) -> tuple[bytes, str]:
    """Stream the first working URL to `dest`; return (bytes, url)."""
    last_error = None
    for url in urls:
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "vlacky-milkyway/1.0"})
            payload = bytearray()
            with urllib.request.urlopen(request, timeout=300) as response:
                while True:
                    chunk = response.read(1 << 20)
                    if not chunk:
                        break
                    payload += chunk
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(bytes(payload))
            return bytes(payload), url
        except Exception as error:  # noqa: BLE001 - report every tried URL
            last_error = error
            print(f"warning: download failed for {url}: {error}", file=sys.stderr)
    raise RuntimeError(f"could not download the Milky Way EXR from {urls}: {last_error}")


def load_exr(path: Path) -> np.ndarray:
    """Load the HDR EXR as float32 RGB (OpenCV returns BGR)."""
    image = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    if image is None:
        raise RuntimeError(
            f"OpenCV could not read {path} as EXR; needs a build with "
            "OpenEXR support and OPENCV_IO_ENABLE_OPENEXR=1")
    if image.ndim == 2:
        image = np.stack([image] * 3, axis=-1)
    if image.shape[2] == 4:
        image = image[:, :, :3]
    rgb = np.ascontiguousarray(image[:, :, ::-1], dtype=np.float32)  # BGR -> RGB
    rgb = np.nan_to_num(rgb, nan=0.0, posinf=0.0, neginf=0.0)
    return np.maximum(rgb, 0.0)


def cyclic_gaussian_blur(image: np.ndarray, sigma: float, pad: int = 32) -> np.ndarray:
    """Gaussian blur with wrap-around in x (BORDER_WRAP is unavailable in
    some OpenCV builds, so pad by wrapping explicitly and crop back)."""
    if sigma <= 0:
        return image
    padded = np.pad(image, ((pad, pad), (pad, pad), (0, 0)), mode="wrap")
    blurred = cv2.GaussianBlur(padded, (0, 0), sigma)
    return blurred[pad:-pad, pad:-pad]


def suppress_spikes(image: np.ndarray) -> np.ndarray:
    """Cap isolated bright point spikes, then smooth multiscale.

    The ceiling follows a blurred copy of the map, so extended bright
    structure (galactic core, star clouds) passes through largely
    unchanged while a lone hot pixel, whose blurred neighbourhood
    stays dark, is pulled down to a faint diffuse glow instead of a
    hard clipping dot. The capped map is then blended toward a wider
    Gaussian blur (silky painterly glow): single faint Gaia sources
    lose their sandy grain on the dark sky, while degree-scale band
    structure and the dark dust lanes (whose edges are also degrees
    wide) survive the few-pixel blur essentially untouched.
    """
    blur = cyclic_gaussian_blur(image, SPIKE_SIGMA)
    capped = np.minimum(image, blur * SPIKE_CAP_FACTOR + SPIKE_CAP_EPSILON)
    silky = cyclic_gaussian_blur(capped, SMOOTH_SIGMA)
    work = capped * (1.0 - SMOOTH_BLEND) + silky * SMOOTH_BLEND
    return cyclic_gaussian_blur(work, SOFT_SIGMA)


def _smoothstep01(t: np.ndarray) -> np.ndarray:
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def latitude_envelope(shape) -> np.ndarray:
    """Per-pixel multiplier: 1 at |b| <= ENVELOPE_FULL_DEG, smoothstep
    down to exactly 0 at |b| >= ENVELOPE_ZERO_DEG, raised near the
    Magellanic Clouds by soft circular windows (angular distance to
    each Cloud centre: 1 inside the full radius, 0 outside the zero
    radius). Row 0 is b=+90 (v=0 at the top of the SVS map) and the
    longitude follows u = 0.5 - l/360 (l increasing leftward). The
    Clouds combine with the latitude falloff by the smooth screen
    blend 1 - (1 - base) * (1 - window), so the result is continuous
    everywhere and exactly 0 away from the Clouds at |b| >= 48 deg."""
    height, width = shape
    rows = np.arange(height, dtype=np.float64)
    lat = 90.0 - (rows + 0.5) / float(height) * 180.0
    base = 1.0 - _smoothstep01(
        (np.abs(lat) - ENVELOPE_FULL_DEG) / (ENVELOPE_ZERO_DEG - ENVELOPE_FULL_DEG))
    envelope = np.repeat(base[:, None], width, axis=1)
    cols = np.arange(width, dtype=np.float64)
    lon = (0.5 - (cols + 0.5) / float(width)) * 360.0
    lat_rad = np.deg2rad(lat)[:, None]
    lon_rad = np.deg2rad(lon)[None, :]
    window = np.zeros((height, width), dtype=np.float64)
    for cloud_l, cloud_b, full_r, zero_r in CLOUD_WINDOWS:
        cos_ang = (np.sin(lat_rad) * np.sin(np.deg2rad(cloud_b))
                   + np.cos(lat_rad) * np.cos(np.deg2rad(cloud_b))
                   * np.cos(lon_rad - np.deg2rad(cloud_l)))
        ang = np.rad2deg(np.arccos(np.clip(cos_ang, -1.0, 1.0)))
        cloud = 1.0 - _smoothstep01((ang - full_r) / (zero_r - full_r))
        window = np.maximum(window, cloud)
    envelope = 1.0 - (1.0 - envelope) * (1.0 - window)
    return envelope.astype(np.float32)


def zero_beyond_envelope(pixels: np.ndarray) -> np.ndarray:
    """Force strict RGB 0 on every row at |b| >= ENVELOPE_ZERO_DEG in
    a quantized pixel array (row 0 is b=+90). The downscale to the
    shipped size can blend a partially-zero boundary row; this pass
    makes the |b| >= 48 deg guarantee exact in the final PNG."""
    height = pixels.shape[0]
    rows = np.arange(height, dtype=np.float64)
    lat = np.abs(90.0 - (rows + 0.5) / float(height) * 180.0)
    out = np.array(pixels, copy=True)
    out[lat >= ENVELOPE_ZERO_DEG] = 0
    return out


def srgb_encode(linear: np.ndarray) -> np.ndarray:
    x = np.maximum(linear, 0.0)
    encoded = np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1.0 / 2.4) - 0.055)
    return np.clip(encoded, 0.0, 1.0).astype(np.float32)


def stylize(image: np.ndarray) -> np.ndarray:
    """Source-linear RGB -> display sRGB float in [0, 1]."""
    work = suppress_spikes(image)
    work = np.maximum(work - BACKGROUND_FLOOR, 0.0)
    work = (work * latitude_envelope(work.shape[:2])[:, :, None]).astype(np.float32)
    luminance = np.dot(work, np.array([0.2126, 0.7152, 0.0722], dtype=np.float32))
    # Partial desaturation toward luminance (silver-cream, muted).
    work = luminance[:, :, None] + SATURATION * (work - luminance[:, :, None])
    # Hue-preserving filmic exposure on luminance: L' = 1 - exp(-gain*L).
    exposure = np.where(luminance > 1e-6,
                        (1.0 - np.exp(-FILMIC_GAIN * luminance)) / np.maximum(luminance, 1e-6),
                        FILMIC_GAIN)
    work = work * exposure[:, :, None]
    return srgb_encode(work)


def cyclic_resize(image: np.ndarray, out_width: int, out_height: int, pad: int = 48) -> np.ndarray:
    """Downscale (or same-size) with wrap padding in x so texels near the
    seam blend with the opposite edge exactly like interior texels."""
    padded = np.pad(image, ((0, 0), (pad, pad), (0, 0)), mode="wrap")
    scale = out_width / float(image.shape[1])
    padded_width = int(round(padded.shape[1] * scale))
    resized = cv2.resize(padded, (padded_width, out_height), interpolation=cv2.INTER_AREA)
    start = int(round(pad * scale))
    return np.ascontiguousarray(resized[:, start:start + out_width])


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


def region_mean_luminance(image: np.ndarray, l0: float, l1: float, b0: float, b1: float) -> float:
    """Mean sRGB luminance (0..255) over a galactic box; l in degrees
    (may cross the l=180 seam), b in degrees. u = 0.5 - l/360, v row =
    (0.5 - b/180) * height."""
    height, width = image.shape[:2]
    lum = np.dot(image[:, :, :3].astype(np.float64), np.array([0.2126, 0.7152, 0.0722]))
    x_start = int(((0.5 - l0 / 360.0) % 1.0) * width)
    box_width = max(1, int(round(abs(l1 - l0) / 360.0 * width)))
    xs = (x_start + np.arange(box_width)) % width
    y_lo = int((0.5 - max(b0, b1) / 180.0) * height)
    y_hi = int((0.5 - min(b0, b1) / 180.0) * height)
    box = lum[min(max(y_lo, 0), height):max(min(y_hi, height), 0)][:, xs]
    return float(box.mean()) if box.size else 0.0


REGIONS = {
    "galactic_center_l0_b0": (-5.0, 5.0, -5.0, 5.0),
    "cygnus_deneb_l84_b2": (79.0, 89.0, -3.0, 7.0),
    "cassiopeia_schedar_l121_b-6": (116.0, 126.0, -11.0, -1.0),
    "carina_l285_b0": (280.0, 290.0, -5.0, 5.0),
    "lmc_l280_b-33": (277.5, 283.5, -35.9, -29.9),
    "anticenter_l180_b0": (175.0, 185.0, -5.0, 5.0),
    "north_galactic_pole_b85": (-5.0, 5.0, 80.0, 90.0),
    "south_galactic_pole_b-85": (-5.0, 5.0, -90.0, -80.0),
}


def seam_stats(image: np.ndarray) -> dict:
    """Mean absolute column-to-column jump at the u=0/u=1 seam versus the
    interior (a seamless wrap keeps the two comparable)."""
    lum = np.dot(image[:, :, :3].astype(np.float64), np.array([0.2126, 0.7152, 0.0722]))
    seam = float(np.abs(lum[:, 0] - lum[:, -1]).mean())
    interior = float(np.abs(np.diff(lum, axis=1)).mean())
    return {"seam_mean_abs_jump_255": seam, "interior_mean_abs_jump_255": interior}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--input", help="local milkyway_2020_4k_gal.exr copy for offline replay")
    parser.add_argument("--url", action="append", help="EXR URL (repeatable, tried in order)")
    parser.add_argument("--width", type=int, default=DEFAULT_WIDTH,
                        help="chosen output width in pixels (height = width / 2)")
    parser.add_argument("--output-dir", type=Path,
                        default=Path(__file__).resolve().parents[2] / "data" / "astronomy")
    parser.add_argument("--candidates-dir", type=Path,
                        default=Path(os.environ.get("TEMP", ".")) / "vlacky-asky3-mw-res",
                        help="scratch dir for the EXR and the size candidates")
    args = parser.parse_args(argv)
    if args.width <= 0 or args.width % 2:
        raise RuntimeError("--width must be a positive even pixel count")
    width, height = args.width, args.width // 2
    candidates_dir: Path = args.candidates_dir
    candidates_dir.mkdir(parents=True, exist_ok=True)
    output_dir: Path = args.output_dir
    output_dir.mkdir(parents=True, exist_ok=True)

    if args.input:
        raw = Path(args.input).read_bytes()
        exr_path = Path(args.input)
        input_origin = f"local file: {Path(args.input).name}"
    else:
        exr_path = candidates_dir / SOURCE_FILE
        raw, source_url = download(args.url or [SOURCE_URL], exr_path)
        input_origin = source_url
    input_sha256 = sha256_hex(raw)
    print(f"input: {exr_path} bytes={len(raw)} sha256={input_sha256} from {input_origin}")

    source = load_exr(exr_path)
    src_h, src_w = source.shape[:2]
    print(f"source: {src_w}x{src_h} float32 RGB, max={float(source.max()):.4f}")
    srgb = stylize(source)

    candidates = []
    chosen_bytes = None
    chosen_sha256 = None
    for cand_w in CANDIDATE_WIDTHS:
        cand_h = cand_w // 2
        resized = cyclic_resize(srgb, cand_w, cand_h)
        pixels = zero_beyond_envelope(
            np.clip(np.round(resized * 255.0), 0, 255).astype(np.uint8))
        path = candidates_dir / f"milky_way_{cand_w}x{cand_h}.png"
        Image.fromarray(pixels, mode="RGB").save(path)
        data = path.read_bytes()
        entry = {
            "width": cand_w,
            "height": cand_h,
            "png_bytes": len(data),
            "png_sha256": sha256_hex(data),
            "etc2_mipmapped_bytes_theoretical": mipmapped_bytes(cand_w, cand_h, 4.0),
            "bptc_mipmapped_bytes_theoretical": mipmapped_bytes(cand_w, cand_h, 8.0),
            "candidate_file": path.name,
        }
        candidates.append(entry)
        print("candidate %dx%d: png=%d B, ETC2+mips~%d B, BPTC+mips~%d B" % (
            cand_w, cand_h, entry["png_bytes"],
            entry["etc2_mipmapped_bytes_theoretical"], entry["bptc_mipmapped_bytes_theoretical"]))
        if cand_w == width:
            chosen_bytes, chosen_sha256 = data, entry["png_sha256"]
    if chosen_bytes is None:
        raise RuntimeError(f"--width {width} is not one of the candidates {CANDIDATE_WIDTHS}")

    out_path = output_dir / "milky_way.png"
    out_path.write_bytes(chosen_bytes)
    chosen_pixels = zero_beyond_envelope(np.asarray(Image.fromarray(
        np.clip(np.round(cyclic_resize(srgb, width, height) * 255.0), 0, 255).astype(np.uint8))))
    regions = {name: round(region_mean_luminance(chosen_pixels, *box), 2)
               for name, box in REGIONS.items()}
    seam = seam_stats(chosen_pixels)
    print(f"chose {width}x{height}: {out_path} bytes={len(chosen_bytes)} sha256={chosen_sha256}")
    print(f"regions (mean sRGB luminance 0..255): {regions}")
    print(f"seam: {seam}")

    manifest = {
        "format": "Derived PNG texture (sRGB) built from the NASA SVS 4851 HDR EXR; see processing below",
        "source": "NASA Deep Star Maps 2020 (SVS 4851), purely galactic layer milkyway_2020_4k_gal.exr (no bright Hipparcos/Tycho star layer)",
        "source_url": SOURCE_URL,
        "input_origin": input_origin,
        "version": "Deep Star Maps 2020, updated 2021-01-04 (exact Hipparcos/Gaia ICRS -> Galactic transformation)",
        "source_updated": "2021-01-04",
        "license": "Public Domain (U.S. Government Work)",
        "attribution": "Ernie Wright, Laurence Schuler, Ian Jones (NASA/GSFC Scientific Visualization Studio); Gaia DR2 star data: ESA/Gaia/DPAC",
        "coordinate_system": "Galactic, equirectangular, centred on l=0 deg; l increases leftward (east in the sky), b=+90 deg at the top; u = fposmod(0.5 - l/TAU, 1), v = 0.5 - b/PI",
        "projection": "Galactic equirectangular (plate carree in l/b)",
        "input": {"file": SOURCE_FILE, "bytes": len(raw), "sha256": input_sha256,
                  "width": src_w, "height": src_h,
                  "note": "source EXR is build input only; it is never shipped in the repository or the game distribution"},
        "output": {"file": "milky_way.png", "width": width, "height": height,
                   "bytes": len(chosen_bytes), "sha256": chosen_sha256},
        "resolution_candidates": candidates,
        "candidates_dir": "%TEMP%\\vlacky-asky3-mw-res (scratch only, not shipped)",
        "processing": {
            "spike_suppression": f"cap at {SPIKE_CAP_FACTOR} x Gaussian(sigma={SPIKE_SIGMA}px) + {SPIKE_CAP_EPSILON}, blend {SMOOTH_BLEND} toward Gaussian(sigma={SMOOTH_SIGMA}px), then Gaussian(sigma={SOFT_SIGMA}px); all filters wrap cyclically in x (multiscale silky smoothing, kills sandy Gaia grain, keeps degree-scale dust lanes)",
            "background": f"subtract background floor {BACKGROUND_FLOOR}, then smooth latitude envelope: full to {ENVELOPE_FULL_DEG} deg, smoothstep to exactly 0 at {ENVELOPE_ZERO_DEG} deg, with soft circular windows {CLOUD_WINDOWS} (l, b, full radius, zero radius in degrees; LMC then SMC); rows at |b| >= {ENVELOPE_ZERO_DEG} deg forced to strict RGB 0 after quantization",
            "tone": f"calm hue-preserving filmic exposure 1-exp(-{FILMIC_GAIN}*L), partial desaturation SATURATION={SATURATION} toward luminance, sRGB encode (no burnt-white core)",
            "resize": "cyclic wrap-padded INTER_AREA downscale (seamless u=0/u=1), envelope zero rows re-applied after quantization",
        },
        "region_mean_luminance_srgb255": regions,
        "seam": seam,
        "build_command": "python tools/astronomy/build_milky_way.py --input <milkyway_2020_4k_gal.exr> (offline replay) or without --input to download SVS 4851",
    }
    manifest_path = output_dir / "MILKY_WAY_MANIFEST.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"wrote {manifest_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
