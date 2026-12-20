#!/usr/bin/env python3
"""Reproducible full-surface Sun maps for the filtered telescope
(Stage C), composed from NASA SDO browse images around the total
eclipse of 2026-08-12.

Sources (downloaded only into the scratch dir, never shipped):
- https://sdo.gsfc.nasa.gov/assets/img/browse/YYYY/MM/DD/ files
  YYYYMMDD_HHMMSS_{1024,2048}_{HMIIF,0304}.jpg, one image per day
  near 18:00 UTC for 27 days (2026-07-30 .. 2026-08-26 exclusive),
  about one synodic Carrington rotation. HMIIF = HMI flattened
  white light (sunspots), 0304 = AIA 304 Angstrom (red, artificial
  colour). SDO/HMI/AIA images are not copyrighted unless noted;
  attribution requested: "Courtesy of NASA/SDO and the AIA, EVE,
  and HMI science teams." (https://sdo.gsfc.nasa.gov/data/rules.php)

Method (no AI, no retouching beyond the documented transforms):
- Disc centre/radius per image from the bright-disc threshold
  (the small caption text sits outside the disc and is excluded).
- Orientation is proved, not assumed: SDO browse images are
  north-up; the script tracks the darkest compact spot group
  between the first two days and records its drift direction
  (spots move left to right = east limb to west limb) in the
  manifest. The final sky orientation is verified by rendering
  the game map at 2026-08-12 18:00 UTC against the real HMI
  image of that instant (see work/astronomical-sky.md).
- Each output texel (Carrington longitude/latitude) is sampled
  in every image through that image's P/B0/L0 (Meeus ch. 28),
  keeping the near-central strips (mu = cos angle from disc
  centre > 0.45, weight mu^4) and dividing out a mild limb
  profile so joins stay uniform (the game re-adds limb
  darkening with a non-rotating overlay). Unseen polar rows are
  filled from the nearest sampled latitude row.
- Outputs (JPEG, <= 2048x1024, ~1.5 MB total) go to
  data/astronomy/telescope/: sun_hmi.jpg (white light),
  sun_304.jpg (304 A), sun_glow.png (radial off-limb profile
  of the stacked 304 images, for the big-picture glow), and
  SUN_MANIFEST.json (files, dates, SHA-256 of inputs/outputs).

Honesty: the surface is real but fixed to summer 2026; for other
dates the spots are illustrative (said in the player docs).

Usage:
    python tools/astronomy/build_sun_maps.py
        [--src-dir %TEMP%\\vlacky-sun-src] [--output-dir data/astronomy/telescope]
        [--days 27] [--quality 88]
"""

import argparse
import hashlib
import json
import math
import re
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

import numpy as np
from PIL import Image

SDO_BASE = "https://sdo.gsfc.nasa.gov/assets/img/browse"
CREDIT = "Courtesy of NASA/SDO and the AIA, EVE, and HMI science teams."

# --- Meeus ch. 28 (identical formulas to solar_rotation.gd) ---


def julian_date(dt: datetime) -> float:
    y, m = dt.year, dt.month
    if m <= 2:
        y -= 1
        m += 12
    a = y // 100
    b = 2 - a + a // 4
    day_frac = dt.hour / 24 + dt.minute / 1440 + dt.second / 86400
    return (int(365.25 * (y + 4716)) + int(30.6001 * (m + 1)) + dt.day
            + day_frac + b - 1524.5)


def delta_t_seconds(jd_utc: float) -> float:
    # Espenak-Meeus polynomial, 2005-2050 piece (the build window).
    year = 2000.0 + (jd_utc - 2451545.0) / 365.25
    return 62.92 + 0.32217 * (year - 2000.0) + 0.005589 * (year - 2000.0) ** 2


def sun_ecliptic_longitude_deg(jd_utc: float) -> float:
    jd_tt = jd_utc + delta_t_seconds(jd_utc) / 86400.0
    t = (jd_tt - 2451545.0) / 36525.0
    l0 = (280.46646 + t * (36000.76983 + 0.0003032 * t)) % 360.0
    m_anom = 357.52911 + t * (35999.05029 - 0.0001537 * t)
    ecc = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    m_rad = math.radians(m_anom)
    center = ((1.914602 - t * (0.004817 + 0.000014 * t)) * math.sin(m_rad)
              + (0.019993 - 0.000101 * t) * math.sin(2 * m_rad)
              + 0.000289 * math.sin(3 * m_rad))
    true_lon = l0 + center
    omega = 125.04 - 1934.136 * t
    lam_app = (true_lon - 0.00569 - 0.00478 * math.sin(math.radians(omega))) % 360.0
    return lam_app


def mean_obliquity_deg(jd_tt: float) -> float:
    t = (jd_tt - 2451545.0) / 36525.0
    arcsec = (84381.448 - 46.8150 * t - 0.00059 * t * t
              + 0.001813 * t * t * t)
    return arcsec / 3600.0


def pb0l0(jd_utc: float):
    jd_tt = jd_utc + delta_t_seconds(jd_utc) / 86400.0
    lam = sun_ecliptic_longitude_deg(jd_utc)
    eps = mean_obliquity_deg(jd_tt)
    k_node = 73.6667 + 1.3958333 * ((jd_tt - 2396758.0) / 36525.0)
    delta = math.radians(lam - k_node)
    incl = math.radians(7.25)
    x = math.degrees(math.atan(-math.cos(math.radians(lam))
                               * math.tan(math.radians(eps))))
    y = math.degrees(math.atan(-math.cos(delta) * math.tan(incl)))
    b0 = math.degrees(math.asin(max(-1.0, min(1.0,
                             math.sin(delta) * math.sin(incl)))))
    psi = math.atan2(-math.cos(incl) * math.sin(delta), -math.cos(delta))
    w = (jd_tt - 2398220.0) * 360.0 / 25.38
    l0 = (math.degrees(psi) - w) % 360.0
    return x + y, b0, l0


# --- SDO fetching -------------------------------------------------


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def download(url: str, dest: Path) -> bytes:
    if dest.exists() and dest.stat().st_size > 10000:
        return dest.read_bytes()
    request = urllib.request.Request(
        url, headers={"User-Agent": "vlacky-sun-maps/1.0"})
    with urllib.request.urlopen(request, timeout=300) as response:
        data = response.read()
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(data)
    return data


def list_day(src_dir: Path, day) -> str:
    cache = src_dir / f"index_{day:%Y%m%d}.html"
    if cache.exists():
        return cache.read_text(encoding="utf-8", errors="ignore")
    url = f"{SDO_BASE}/{day:%Y/%m/%d}/"
    request = urllib.request.Request(
        url, headers={"User-Agent": "vlacky-sun-maps/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response:
        text = response.read().decode("utf-8", errors="ignore")
    src_dir.mkdir(parents=True, exist_ok=True)
    cache.write_text(text, encoding="utf-8")
    return text


def pick_file(index_html: str, day, channel: str, size: int,
              target: datetime) -> str:
    pattern = re.compile(
        r"(\d{8})_(\d{6})_" + str(size) + r"_(" + channel + r")\.jpg")
    best = None
    best_gap = None
    for m in pattern.finditer(index_html):
        stamp = datetime.strptime(m.group(1) + m.group(2), "%Y%m%d%H%M%S")
        stamp = stamp.replace(tzinfo=timezone.utc)
        gap = abs((stamp - target).total_seconds())
        if best_gap is None or gap < best_gap:
            best_gap = gap
            best = m.group(0)
    if best is None:
        raise RuntimeError(f"no {channel} file for {day}")
    return best


# --- Image geometry -----------------------------------------------


def disc_geometry(img: np.ndarray):
    """(cx, cy, radius) of the bright disc from a luminance bbox."""
    lum = img[..., :3].astype(np.float32).mean(axis=2)
    mask = lum > 80.0
    ys, xs = np.nonzero(mask)
    if len(xs) < 1000:
        raise RuntimeError("disc not found")
    x0, x1 = float(xs.min()), float(xs.max())
    y0, y1 = float(ys.min()), float(ys.max())
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    radius = ((x1 - x0) + (y1 - y0)) / 4.0
    return cx, cy, radius


def darkest_spot(img: np.ndarray, geom):
    """Centroid of the darkest compact blob inside the disc (the
    largest sunspot group core): threshold the darkest percentile."""
    cx, cy, radius = geom
    lum = img[..., :3].astype(np.float32).mean(axis=2)
    yy, xx = np.mgrid[0:lum.shape[0], 0:lum.shape[1]]
    inside = (xx - cx) ** 2 + (yy - cy) ** 2 < (radius * 0.92) ** 2
    vals = lum[inside]
    thresh = np.percentile(vals, 0.05)
    dark = inside & (lum <= thresh)
    ys, xs = np.nonzero(dark)
    if len(xs) == 0:
        return None
    return float(xs.mean()), float(ys.mean())


def sample_image(img: np.ndarray, geom, p_deg, b0_deg, l0_deg,
                 lon_grid, lat_grid):
    """Sample one disc image onto the Carrington grid.

    lon_grid/lat_grid: (H, W) heliographic coords per texel.
    Returns ((H, W, 3) float colours, (H, W) weights) with zero
    weight outside the near-central strip.
    Heliographic frame: z = pole, x = prime meridian, y = lon 90
    (westward, the rotation direction). Sub-observer direction s
    has lat B0, lon L0. Screen basis: up = projected pole n,
    right = n x s (west, increasing longitude projected)."""
    cx, cy, radius = geom
    lat = np.radians(lat_grid)
    lon = np.radians(lon_grid)
    dx = np.cos(lat) * np.cos(lon)
    dy = np.cos(lat) * np.sin(lon)
    dz = np.sin(lat)
    b0 = math.radians(b0_deg)
    l0 = math.radians(l0_deg)
    sx = math.cos(b0) * math.cos(l0)
    sy = math.cos(b0) * math.sin(l0)
    sz = math.sin(b0)
    mu = dx * sx + dy * sy + dz * sz
    # n = normalize(pole - s * (pole.s)); pole = (0,0,1), pole.s = sz
    nx, ny, nz = -sx * sz, -sy * sz, 1.0 - sz * sz
    norm_n = math.sqrt(max(nx * nx + ny * ny + nz * nz, 1e-12))
    nx, ny, nz = nx / norm_n, ny / norm_n, nz / norm_n
    # right = n x s
    rx, ry, rz = ny * sz - nz * sy, nz * sx - nx * sz, nx * sy - ny * sx
    # Screen coords: x_scr proportional to d.right, y_scr to d.up,
    # with the disc radius = angular radius at the limb (mu=0).
    # Orthographic image: pixel offset = R * (d.right, d.north).
    dn = dx * nx + dy * ny + dz * nz
    dr = dx * rx + dy * ry + dz * rz
    px = cx + dr * radius
    py = cy - dn * radius
    h_img, w_img = img.shape[:2]
    weights = np.where(mu > 0.45, mu ** 4, 0.0).astype(np.float64)
    inside = (px >= 0) & (px <= w_img - 2) & (py >= 0) & (py <= h_img - 2) \
        & (weights > 0)
    weights = np.where(inside, weights, 0.0)
    # Bilinear sample (numpy indexing).
    x0 = np.clip(np.floor(px).astype(np.int64), 0, w_img - 2)
    y0 = np.clip(np.floor(py).astype(np.int64), 0, h_img - 2)
    fx = np.clip(px - x0, 0.0, 1.0)
    fy = np.clip(py - y0, 0.0, 1.0)
    src = img.astype(np.float64)
    top = src[y0, x0] * (1 - fx[..., None]) + src[y0, x0 + 1] * fx[..., None]
    bot = src[y0 + 1, x0] * (1 - fx[..., None]) + src[y0 + 1, x0 + 1] * fx[..., None]
    sampled = top * (1 - fy[..., None]) + bot * fy[..., None]
    # Divide out a mild limb profile so strips join uniformly.
    comp = np.clip(0.35 + 0.65 * np.power(np.clip(mu, 0.0, 1.0), 0.8), 0.35, 1.0)
    sampled = sampled / comp[..., None] * 0.85
    return sampled * weights[..., None], weights


def composite(images, out_w, out_h):
    """images: list of (array, geom, P, B0, L0). Weighted blend."""
    lon_1d = (np.arange(out_w) + 0.5) / out_w * 360.0
    lat_1d = 90.0 - (np.arange(out_h) + 0.5) / out_h * 180.0
    lon_grid, lat_grid = np.meshgrid(lon_1d, lat_1d)
    acc = np.zeros((out_h, out_w, 3), dtype=np.float64)
    wsum = np.zeros((out_h, out_w), dtype=np.float64)
    for img, geom, p_deg, b0_deg, l0_deg in images:
        sampled, weights = sample_image(
            img, geom, p_deg, b0_deg, l0_deg, lon_grid, lat_grid)
        acc += sampled
        wsum += weights
    filled = np.where(wsum[..., None] > 0, acc / np.maximum(wsum[..., None], 1e-12), 0.0)
    # First fix holes inside sampled rows, only then fill unseen
    # rows (poles) from the nearest sampled row - copies must see
    # the fixed rows (the north-pole copy otherwise grabs the raw
    # partial row of mostly-black texels).
    valid_rows = np.nonzero((wsum > 0).any(axis=1))[0]
    if len(valid_rows) == 0:
        raise RuntimeError("no coverage")
    for y in valid_rows:
        holes = wsum[y] <= 0
        if holes.any():
            good = np.nonzero(~holes)[0]
            row = filled[y]
            idx = np.searchsorted(good, np.nonzero(holes)[0])
            idx = np.clip(idx, 0, len(good) - 1)
            row[holes] = row[good[idx]]
            filled[y] = row
    for y in range(out_h):
        if not (wsum[y] > 0).any():
            nearest = valid_rows[np.argmin(np.abs(valid_rows - y))]
            # Pole fill: blur the nearest sampled row cyclically
            # and blend toward its mean colour with distance, so
            # the unseen caps stay plausible without streaks or a
            # bright copied band edge.
            row = filled[nearest]
            wide = 129 if out_w >= 1024 else 65
            acc_row = np.zeros_like(row)
            for shift in range(-wide // 2, wide // 2 + 1, 16):
                acc_row += np.roll(row, shift, axis=0)
            acc_row /= len(range(-wide // 2, wide // 2 + 1, 16))
            dist = abs(int(y) - int(nearest))
            span = max(1, out_h // 2 - int(nearest))
            t = min(1.0, dist / float(span))
            mean_col = row.mean(axis=0, keepdims=True)
            filled[y] = acc_row * (1.0 - 0.7 * t) + mean_col * (0.7 * t)
    return np.clip(filled, 0, 255).astype(np.uint8), float((wsum > 0).mean())


def radial_glow(images_304, size=512):
    """Median radial profile (radius in disc radii) of stacked
    304 images -> soft off-limb glow texture (RGBA)."""
    radii = np.linspace(0.9, 1.6, 256)
    prof = np.zeros(len(radii))
    counts = np.zeros(len(radii))
    for img, geom, _p, _b, _l in images_304[:14]:
        cx, cy, radius = geom
        h_img, w_img = img.shape[:2]
        small = np.array(Image.fromarray(img[..., :3].astype(np.uint8)).resize((512, 512)))
        lum_s = small.astype(np.float64).mean(axis=2)
        cx_s, cy_s, r_s = cx / w_img * 512.0, cy / h_img * 512.0, radius / w_img * 512.0
        yy, xx = np.mgrid[0:512, 0:512]
        r_px = np.sqrt((xx - cx_s) ** 2 + (yy - cy_s) ** 2) / r_s
        for i, rr in enumerate(radii):
            band = (r_px >= rr - 0.004) & (r_px < rr + 0.004)
            if band.any():
                prof[i] += float(np.median(lum_s[band]))
                counts[i] += 1
    prof = np.where(counts > 0, prof / np.maximum(counts, 1), 0.0)
    peak = prof.max() if prof.max() > 0 else 1.0
    yy, xx = np.mgrid[0:size, 0:size]
    centre = size / 2.0
    r_norm = np.sqrt((xx - centre) ** 2 + (yy - centre) ** 2) / centre
    alpha = np.interp(r_norm, radii, prof / peak, left=0.0, right=0.0)
    alpha = np.where(r_norm < 0.96, 0.0, alpha)
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[..., 0] = 255
    rgba[..., 1] = 90
    rgba[..., 2] = 60
    rgba[..., 3] = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    return rgba


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--src-dir", default=r"%TEMP%\vlacky-sun-src")
    parser.add_argument("--output-dir", default="data/astronomy/telescope")
    parser.add_argument("--days", type=int, default=27)
    parser.add_argument("--quality", type=int, default=88)
    args = parser.parse_args()
    src_dir = Path(args.src_dir.replace("%TEMP%", __import__("os").environ.get("TEMP", "")))
    out_dir = Path(args.output_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    start = datetime(2026, 7, 30, 18, 0, tzinfo=timezone.utc)
    instants = [start + timedelta(days=i) for i in range(args.days)]

    hmi_images = []
    img304_images = []
    manifest_inputs = []
    for target in instants:
        index = list_day(src_dir, target.date())
        jd = julian_date(target)
        for channel, size, sink in (("HMIIF", 2048, hmi_images),
                                    ("0304", 2048, img304_images)):
            fname = pick_file(index, target.date(), channel, size, target)
            url = f"{SDO_BASE}/{target:%Y/%m/%d}/{fname}"
            data = download(url, src_dir / fname)
            img = np.array(Image.open(src_dir / fname).convert("RGB"))
            geom = disc_geometry(img)
            stamp = datetime.strptime(fname[:15], "%Y%m%d_%H%M%S").replace(
                tzinfo=timezone.utc)
            p_deg, b0_deg, l0_deg = pb0l0(julian_date(stamp))
            sink.append((img, geom, p_deg, b0_deg, l0_deg))
            manifest_inputs.append({
                "file": fname, "url": url, "sha256": sha256_hex(data),
                "channel": channel, "centre_px": [geom[0], geom[1]],
                "radius_px": geom[2], "P_deg": p_deg, "B0_deg": b0_deg,
                "L0_deg": l0_deg,
            })
            print(f"{fname}: centre=({geom[0]:.1f},{geom[1]:.1f}) "
                  f"r={geom[2]:.1f} P={p_deg:.2f} B0={b0_deg:.2f} L0={l0_deg:.2f}")

    # Orientation proof: darkest spot drift over the first days
    # (north-up SDO images; spots travel east->west limb).
    proof = {}
    spots = []
    for img, geom, _p, _b, _l in hmi_images[:3]:
        spots.append(darkest_spot(img, geom))
    proof["spot_centroids_first_days_px"] = spots
    if all(s is not None for s in spots):
        drift = spots[-1][0] - spots[0][0]
        proof["spot_drift_x_px"] = drift
        proof["spots_move_left_to_right"] = bool(drift > 5.0)
    print("orientation proof:", proof)

    hmi_map, hmi_cov = composite(hmi_images, 2048, 1024)
    map304, cov304 = composite(img304_images, 1024, 512)
    glow = radial_glow(img304_images)

    outputs = {}
    for name, arr, fmt, kw in (
            ("sun_hmi.jpg", hmi_map, "JPEG", {"quality": args.quality}),
            ("sun_304.jpg", map304, "JPEG", {"quality": args.quality}),
            ("sun_glow.png", glow, "PNG", {})):
        path = out_dir / name
        Image.fromarray(arr).save(path, format=fmt, **kw)
        outputs[name] = {"sha256": sha256_hex(path.read_bytes()),
                         "bytes": path.stat().st_size,
                         "size": list(arr.shape[1::-1]) if arr.ndim == 3 else None}
        print(name, outputs[name], "coverage", hmi_cov if name == "sun_hmi.jpg" else cov304)

    # Cross-check the Python Meeus port against the GDScript one
    # (Example 28.a values are pinned in the GDScript tests).
    _p, _b, _l = pb0l0(julian_date(datetime(1992, 10, 13, tzinfo=timezone.utc)) + 59.0 / 86400.0)
    manifest = {
        "credit": CREDIT,
        "sources": "NASA SDO browse (sdo.gsfc.nasa.gov/assets/img/browse)",
        "window_start_utc": instants[0].isoformat(),
        "window_days": args.days,
        "orientation_proof": proof,
        "meeus_28a_python_check": {"P_deg": _p, "B0_deg": _b, "L0_deg": _l},
        "coverage": {"sun_hmi.jpg": hmi_cov, "sun_304.jpg": cov304},
        "inputs": manifest_inputs,
        "outputs": outputs,
        "note": ("Real SDO surface of summer 2026 only; spots on other "
                 "dates are illustrative. 304 A is ultraviolet in "
                 "artificial colour, not what a filter shows."),
    }
    (out_dir / "SUN_MANIFEST.json").write_text(
        json.dumps(manifest, indent=1), encoding="utf-8")
    total = sum(v["bytes"] for v in outputs.values())
    print(f"total runtime bytes: {total}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
