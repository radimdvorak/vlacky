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


def _bilinear(img2d, xs, ys):
    h, w = img2d.shape
    x0 = np.clip(np.floor(xs).astype(np.int64), 0, w - 2)
    y0 = np.clip(np.floor(ys).astype(np.int64), 0, h - 2)
    fx = np.clip(xs - x0, 0.0, 1.0)
    fy = np.clip(ys - y0, 0.0, 1.0)
    top = img2d[y0, x0] * (1 - fx) + img2d[y0, x0 + 1] * fx
    bot = img2d[y0 + 1, x0] * (1 - fx) + img2d[y0 + 1, x0 + 1] * fx
    return top * (1 - fy) + bot * fy


def disc_geometry(img: np.ndarray, channel: str = "HMIIF"):
    """(cx, cy, radius) from a robust limb fit, NOT a brightness
    bbox: in AIA 304 images the off-limb glow and the caption
    inflate any threshold bbox (radius ~950 px instead of the
    true ~800 px at 2048, which once baked a black third and
    caption fragments into the map). Here each of 96 rays finds
    its steepest luminance falloff (the limb), and a Kasa circle
    fit with sigma clipping turns the edge points into centre +
    radius - caption/prominence rays are rejected as outliers.
    Sanity bounds come from the known plate scales at 2048 px
    (HMI ~1.0\"/px -> r ~950; AIA ~1.2\"/px -> r ~790)."""
    lum = img[..., :3].astype(np.float64).mean(axis=2)
    if channel != "HMIIF":
        # AIA 304: bbox/ray methods are poisoned by the bright
        # off-limb glow reaching the frame edges and by caption
        # text. Use the azimuthally-median radial profile (glow
        # and caption are azimuthally small) with a small centre
        # search that maximises limb sharpness.
        h_img, w_img = lum.shape
        # Centre search on a 512 px downscale (sharpness only;
        # the result scales back to full size).
        small = np.array(Image.fromarray(np.clip(lum, 0, 255).astype(np.uint8)).resize((512, 512))).astype(np.float64)
        sh, sw = small.shape
        yy, xx = np.mgrid[0:sh, 0:sw]
        flat = small.ravel()
        best = None
        for dy in (-8, -4, 0, 4, 8):
            for dx in (-8, -4, 0, 4, 8):
                cx_t, cy_t = sw / 2.0 + dx, sh / 2.0 + dy
                rr = np.sqrt((xx - cx_t) ** 2 + (yy - cy_t) ** 2).ravel()
                edges = np.arange(125, 276, 3, dtype=np.float64)
                idx = np.digitize(rr, edges)
                sums = np.bincount(idx, weights=flat, minlength=len(edges) + 1)
                cnts = np.bincount(idx, minlength=len(edges) + 1)
                prof = sums[1:1 + len(edges) - 1] / np.maximum(cnts[1:1 + len(edges) - 1], 1)
                grad = -np.gradient(np.convolve(prof, np.ones(3) / 3.0, mode="same"))
                k = int(np.argmax(grad))
                if best is None or grad[k] > best[0]:
                    fit_r = float(edges[k] + 1.5) * (w_img / 512.0)
                    best = (float(grad[k]), float(cx_t * (w_img / 512.0)), float(cy_t * (h_img / 512.0)), fit_r)
        _sharp, cx, cy, radius = best
        scale = w_img / 2048.0
        assert 700 * scale <= radius <= 900 * scale, \
            f"0304 profile limb radius {radius:.1f} outside plate-scale bounds"
        return float(cx), float(cy), float(radius)
    bright = lum > 0.35 * np.percentile(lum, 99.5)
    ys, xs = np.nonzero(bright)
    if len(xs) < 1000:
        raise RuntimeError("disc not found")
    cx0 = float(np.median(xs))
    cy0 = float(np.median(ys))
    r0 = float(xs.max() - xs.min()) * 0.5
    lo, hi = (0.72, 1.06) if channel == "HMIIF" else (0.5, 0.94)
    steps = np.arange(0.0, 1.3 * r0, 1.5)
    points = []
    for k in range(96):
        ang = 2.0 * math.pi * k / 96.0
        dx, dy = math.cos(ang), math.sin(ang)
        prof = _bilinear(lum, cx0 + dx * steps, cy0 + dy * steps)
        smooth = np.convolve(prof, np.ones(9) / 9.0, mode="same")
        grad = np.gradient(smooth, steps)
        win = (steps >= lo * r0) & (steps <= hi * r0)
        if not win.any():
            continue
        idx = np.nonzero(win)[0][np.argmin(grad[win])]
        points.append((cx0 + dx * steps[idx], cy0 + dy * steps[idx]))
    pts = np.array(points)
    for _round in range(3):
        x, y = pts[:, 0], pts[:, 1]
        a_mat = np.column_stack([2 * x, 2 * y, np.ones_like(x)])
        sol, *_ = np.linalg.lstsq(a_mat, x * x + y * y, rcond=None)
        cx, cy, c = sol
        radius = math.sqrt(max(c + cx * cx + cy * cy, 1.0))
        resid = np.abs(np.hypot(x - cx, y - cy) - radius)
        mad = np.median(resid) * 1.4826 + 1e-9
        keep = resid <= max(3.0 * mad, 2.0)
        if keep.all() or keep.sum() < 40:
            break
        pts = pts[keep]
    h_img, w_img = lum.shape
    scale = w_img / 2048.0
    r_lo, r_hi = ((880, 1040) if channel == "HMIIF" else (700, 900))
    assert r_lo * scale <= radius <= r_hi * scale, \
        f"{channel} limb radius {radius:.1f} outside plate-scale bounds"
    assert abs(cx - w_img / 2) <= 170 * scale and abs(cy - h_img / 2) <= 170 * scale, \
        f"{channel} limb centre ({cx:.0f},{cy:.0f}) implausible"
    return float(cx), float(cy), float(radius)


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
                 lon_grid, lat_grid, mu_gate=0.30):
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
    # Sharp strips: weight mu^12 makes each texel effectively the
    # single most-central image (spots are not smeared across days).
    # Gate mu > 0.30 keeps coverage to ~±75 deg latitude so the
    # partial-coverage seam (and its brightness step) sits in the
    # pole-fill blend zone instead of mid-latitudes.
    weights = np.where(mu > mu_gate, mu ** 12, 0.0).astype(np.float64)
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
    # Normalise by this image's MEASURED radial (limb-residual)
    # profile: median luminance per annulus, smoothed. HMIIF is
    # already flattened, so its residual is nearly flat and this
    # removes only the last few percent - a theoretical profile
    # instead double-corrects it and paints a false latitude
    # gradient (bright poles) into the composite.
    lum_full = img[..., :3].astype(np.float64).mean(axis=2)
    small = np.array(Image.fromarray(np.clip(lum_full, 0, 255).astype(np.uint8)).resize((512, 512))).astype(np.float64)
    sh, sw = small.shape
    yy_i, xx_i = np.mgrid[0:sh, 0:sw]
    rr_img = (np.sqrt((xx_i - cx / w_img * sw) ** 2 + (yy_i - cy / h_img * sh) ** 2)
              / max(radius / w_img * sw, 1.0)).ravel()
    bins = np.linspace(0.0, 1.0, 41)
    idx_b = np.digitize(rr_img, bins)
    sums_b = np.bincount(idx_b, weights=small.ravel(), minlength=42)
    cnts_b = np.bincount(idx_b, minlength=42)
    prof = np.where(cnts_b[1:41] > 0, sums_b[1:41] / np.maximum(cnts_b[1:41], 1), 1.0)
    prof = np.convolve(np.pad(prof, (2, 2), mode="edge"), np.ones(5) / 5.0, mode="valid")
    centre_val = max(prof[0], 1.0)
    r_tex = np.sqrt(np.clip(dn * dn + dr * dr, 0.0, 1.0))
    ratio = np.interp(r_tex, (bins[:-1] + bins[1:]) / 2.0, prof / centre_val)
    ratio = np.clip(ratio, 0.55, 1.10)
    sampled = sampled / ratio[..., None]
    return sampled * weights[..., None], weights


def composite(images, out_w, out_h, mu_gate=0.30, max_dev=0.035, equalise_hue=False):
    """images: list of (array, geom, P, B0, L0). Weighted blend."""
    lon_1d = (np.arange(out_w) + 0.5) / out_w * 360.0
    lat_1d = 90.0 - (np.arange(out_h) + 0.5) / out_h * 180.0
    lon_grid, lat_grid = np.meshgrid(lon_1d, lat_1d)
    acc = np.zeros((out_h, out_w, 3), dtype=np.float64)
    wsum = np.zeros((out_h, out_w), dtype=np.float64)
    for img, geom, p_deg, b0_deg, l0_deg in images:
        sampled, weights = sample_image(
            img, geom, p_deg, b0_deg, l0_deg, lon_grid, lat_grid, mu_gate)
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
            # Fill holes with the row's own median colour plus
            # matching granulation contrast (nearest-texel smear
            # left a visible seam at the coverage edge).
            row = filled[y]
            good_row = row[~holes]
            med_col = np.median(good_row, axis=0)
            lum_g = good_row.mean(axis=1)
            hf_g = lum_g - np.convolve(np.pad(lum_g, (8, 8), mode="wrap"),
                                       np.ones(17) / 17.0, mode="valid")
            contrast_g = float(np.std(hf_g) / max(float(lum_g.mean()), 1.0))
            hx = np.nonzero(holes)[0]
            hash_h = np.sin(hx * 12.9898 + float(y) * 78.233) * 43758.5453
            noise_h = (hash_h - np.floor(hash_h) - 0.5) * 2.0
            row[holes] = med_col[None, :] * (1.0 + noise_h[:, None] * contrast_g)
            filled[y] = row
    for y in range(out_h):
        if not (wsum[y] > 0).any():
            nearest = valid_rows[np.argmin(np.abs(valid_rows - y))]
            # Pole fill: blur the nearest sampled row cyclically,
            # blend toward its mean colour with distance, and add
            # fine granulation noise at the nearest band's measured
            # high-frequency contrast - no band edge, no streaks.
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
            base = acc_row * (1.0 - 0.7 * t) + mean_col * (0.7 * t)
            lum_row = row.mean(axis=1)
            hf = lum_row - np.convolve(np.pad(lum_row, (8, 8), mode="wrap"),
                                       np.ones(17) / 17.0, mode="valid")
            contrast = float(np.std(hf) / max(float(lum_row.mean()), 1.0))
            xs_idx = np.arange(out_w)
            hash_v = np.sin(xs_idx * 12.9898 + float(y) * 78.233) * 43758.5453
            noise = (hash_v - np.floor(hash_v) - 0.5) * 2.0
            filled[y] = base * (1.0 + noise[:, None] * contrast * (0.4 + 0.6 * t))
    # Row normalisation: equalise each row's median luminance to
    # the global median (spots excluded by the median), gains
    # clamped and smoothed vertically. Kills any residual false
    # latitude gradient; the game overlay re-adds limb darkening.
    # equalise_hue (HMI only): per-channel gains - the source
    # images carry a chromatic limb residual (the limb goes
    # relatively redder), which a scalar gain preserves as a
    # false latitude hue gradient.
    win = 9 if out_h >= 1024 else 5
    for _pass in range(4):
        if equalise_hue:
            gains = np.ones((out_h, 3), dtype=np.float64)
            for chan in range(3):
                row_med_c = np.median(filled[:, :, chan], axis=1)
                target_c = float(np.median(row_med_c))
                g_chan = np.clip(target_c / np.maximum(row_med_c, 1.0), 0.72, 1.38)
                gains[:, chan] = np.convolve(
                    np.pad(g_chan, (win // 2, win // 2), mode="edge"),
                    np.ones(win) / float(win), mode="valid")
            filled = filled * gains[:, None, :]
        else:
            lum_map = filled.mean(axis=2)
            row_med = np.median(lum_map, axis=1)
            target = float(np.median(row_med))
            gains = np.clip(target / np.maximum(row_med, 1.0), 0.78, 1.28)
            gains = np.convolve(np.pad(gains, (win // 2, win // 2), mode="edge"), np.ones(win) / float(win), mode="valid")
            filled = filled * gains[:, None, None]
    result = np.clip(filled, 0, 255).astype(np.uint8)
    # Assertions (Stage C acceptance): no black rows, no caption
    # rows, and row-MEDIAN luminance (spots excluded, as briefed)
    # within 3.5% across all latitudes.
    row_mean = result.astype(np.float64).mean(axis=(1, 2))
    assert float(row_mean.min()) > 12.0, \
        f"black/empty map rows remain (min row mean {row_mean.min():.1f})"
    res_med = np.median(result.astype(np.float64).mean(axis=2), axis=1)
    dev = float(np.max(np.abs(res_med / max(float(np.median(res_med)), 1.0) - 1.0)))
    worst = np.argsort(-np.abs(res_med / max(float(np.median(res_med)), 1.0) - 1.0))[:8]
    print(f"composite {out_w}x{out_h}: row-median deviation {dev:.3%} (limit {max_dev:.1%}); worst rows(lat,dev%):",
          [(round(90.0 - (int(y) + 0.5) / out_h * 180.0, 1),
            round(float(res_med[y] / np.median(res_med) - 1.0) * 100.0, 2)) for y in worst])
    assert dev <= max_dev, f"latitude gradient remains: deviation {dev:.3%}"
    if equalise_hue:
        res_f = result.astype(np.float64)
        row_hue = (np.median(res_f[:, :, 0], axis=1)
                   / np.maximum(np.median(res_f[:, :, 2], axis=1), 1.0))
        hue_ratio = float(row_hue.max() / max(float(row_hue.min()), 0.01))
        print(f"composite {out_w}x{out_h}: row hue (median R/B) ratio {hue_ratio:.3f} (limit 1.06)")
        assert hue_ratio <= 1.06, f"latitude hue gradient remains: ratio {hue_ratio:.3f}"
    return result, float((wsum > 0).mean())


def radial_glow(images_304, size=512):
    """Off-limb glow profile (radius in true disc radii, limb fit
    geometry) of stacked 304 images -> glow texture (RGBA).
    Texture mapping (game quad): disc limb at r_norm 0.62 of the
    half-size, glow extends to the texture edge (1.6 disc radii);
    the game scales the quad half-width to disc_half / 0.62.
    Per-annulus 90th percentile (not median) keeps prominences
    visible instead of averaging them away."""
    limb_frac = 0.62
    radii = np.linspace(0.85, 1.6, 151)
    prof = np.zeros(len(radii))
    counts = np.zeros(len(radii))
    for img, geom, _p, _b, _l in images_304[:14]:
        cx, cy, radius = geom
        h_img, w_img = img.shape[:2]
        lum_s = np.array(Image.fromarray(img[..., :3].astype(np.uint8)).resize((1024, 1024))).astype(np.float64).mean(axis=2)
        yy, xx = np.mgrid[0:1024, 0:1024]
        r_px = (np.sqrt((xx - cx / w_img * 1024.0) ** 2 + (yy - cy / h_img * 1024.0) ** 2)
                / max(radius / w_img * 1024.0, 1.0)).ravel()
        edges_g = np.concatenate([[0.0], (radii[:-1] + radii[1:]) / 2.0, [1.7]])
        idx_g = np.digitize(r_px, edges_g) - 1
        flat_lum = lum_s.ravel()
        order = np.lexsort((flat_lum, idx_g))
        sorted_idx = idx_g[order]
        sorted_lum = flat_lum[order]
        starts = np.searchsorted(sorted_idx, np.arange(len(radii)))
        ends = np.searchsorted(sorted_idx, np.arange(len(radii)) + 1)
        for i in range(len(radii)):
            if ends[i] > starts[i]:
                segment = sorted_lum[starts[i]:ends[i]]
                prof[i] += float(segment[int(0.9 * (len(segment) - 1))])
                counts[i] += 1
    prof = np.where(counts > 0, prof / np.maximum(counts, 1), 0.0)
    limb_zone = (radii >= 0.98) & (radii <= 1.12)
    peak = float(prof[limb_zone].max()) if limb_zone.any() else 1.0
    if peak <= 0:
        peak = 1.0
    yy, xx = np.mgrid[0:size, 0:size]
    centre = size / 2.0
    r_norm = np.sqrt((xx - centre) ** 2 + (yy - centre) ** 2) / centre
    r_disc = r_norm / limb_frac
    alpha = np.interp(r_disc, radii, prof / peak, left=0.0, right=0.0)
    alpha = np.where(r_disc < 0.97, 0.0, alpha)
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[..., 0] = 255
    rgba[..., 1] = 90
    rgba[..., 2] = 60
    rgba[..., 3] = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    return rgba


def heliographic_of_pixel(px, py, geom, b0_deg, l0_deg):
    cx, cy, radius = geom
    dn = (cy - py) / radius
    dr = (px - cx) / radius
    q = dn * dn + dr * dr
    if q >= 1.0:
        return None
    mu = math.sqrt(1.0 - q)
    b0 = math.radians(b0_deg)
    l0 = math.radians(l0_deg)
    sx = math.cos(b0) * math.cos(l0)
    sy = math.cos(b0) * math.sin(l0)
    sz = math.sin(b0)
    nx, ny, nz = -sx * sz, -sy * sz, 1.0 - sz * sz
    norm_n = math.sqrt(max(nx * nx + ny * ny + nz * nz, 1e-12))
    nx, ny, nz = nx / norm_n, ny / norm_n, nz / norm_n
    rx, ry, rz = ny * sz - nz * sy, nz * sx - nx * sz, nx * sy - ny * sx
    dx = mu * sx + dn * nx + dr * rx
    dy = mu * sy + dn * ny + dr * ry
    dz = mu * sz + dn * nz + dr * rz
    lon = math.degrees(math.atan2(dy, dx)) % 360.0
    lat = math.degrees(math.asin(max(-1.0, min(1.0, dz))))
    return lon, lat


def spot_groups(img_rgb, geom, size=512):
    """Darkest compact spot groups (centroids in original px)."""
    h_img, w_img = img_rgb.shape[:2]
    small = np.array(Image.fromarray(img_rgb.astype(np.uint8)).resize((size, size)))
    lum = small.astype(np.float64).mean(axis=2)
    cx, cy, radius = geom
    cx_s, cy_s, r_s = cx / w_img * size, cy / h_img * size, radius / w_img * size
    yy, xx = np.mgrid[0:size, 0:size]
    inside = (xx - cx_s) ** 2 + (yy - cy_s) ** 2 < (r_s * 0.98) ** 2
    vals = lum[inside]
    thresh = min(float(np.percentile(vals, 1.5)), 0.62 * float(np.median(vals)))
    dark = inside & (lum <= thresh)
    seen = np.zeros_like(dark)
    groups = []
    for sy in range(size):
        for sx in range(size):
            if not dark[sy, sx] or seen[sy, sx]:
                continue
            stack = [(sy, sx)]
            seen[sy, sx] = True
            pts = []
            while stack:
                y, x = stack.pop()
                pts.append((x, y))
                for ddy in (-1, 0, 1):
                    for ddx in (-1, 0, 1):
                        ny_, nx_ = y + ddy, x + ddx
                        if 0 <= ny_ < size and 0 <= nx_ < size \
                                and dark[ny_, nx_] and not seen[ny_, nx_]:
                            seen[ny_, nx_] = True
                            stack.append((ny_, nx_))
            if len(pts) >= 3:
                mx = sum(p[0] for p in pts) / len(pts) / size * w_img
                my = sum(p[1] for p in pts) / len(pts) / size * h_img
                groups.append({"px": [mx, my], "area": len(pts),
                               "darkness": float(vals.mean() - lum[int(pts[0][1]), int(pts[0][0])])})
    groups.sort(key=lambda g: -g["area"])
    return groups[:6]


def render_disc_from_map(map_img, geom, b0_deg, l0_deg, out_shape):
    """Orthographic disc image of the composite map at one instant
    (inverse of sample_image), in the real source image's exact
    pixel geometry (geom centre/radius, out_shape = (h, w))."""
    cx, cy, radius = geom
    h_map, w_map = map_img.shape[:2]
    out_h, out_w = out_shape
    yy, xx = np.mgrid[0:out_h, 0:out_w]
    dn = (cy - yy) / radius
    dr = (xx - cx) / radius
    q = dn * dn + dr * dr
    mu = np.sqrt(np.clip(1.0 - q, 0.0, 1.0))
    b0 = math.radians(b0_deg)
    l0 = math.radians(l0_deg)
    sx = math.cos(b0) * math.cos(l0)
    sy = math.cos(b0) * math.sin(l0)
    sz = math.sin(b0)
    nx, ny, nz = -sx * sz, -sy * sz, 1.0 - sz * sz
    norm_n = math.sqrt(max(nx * nx + ny * ny + nz * nz, 1e-12))
    nx, ny, nz = nx / norm_n, ny / norm_n, nz / norm_n
    rx, ry, rz = ny * sz - nz * sy, nz * sx - nx * sz, nx * sy - ny * sx
    dx = mu * sx + dn * nx + dr * rx
    dy = mu * sy + dn * ny + dr * ry
    dz = mu * sz + dn * nz + dr * rz
    lon = np.degrees(np.arctan2(dy, dx)) % 360.0
    lat = np.degrees(np.arcsin(np.clip(dz, -1.0, 1.0)))
    u = (lon / 360.0 * w_map - 0.5)
    v = ((90.0 - lat) / 180.0 * h_map - 0.5)
    out = np.zeros((out_h, out_w, 3), dtype=np.float64)
    for ch in range(3):
        out[..., ch] = _bilinear(map_img[..., ch].astype(np.float64), u, v)
    out = np.where((q < 1.0)[..., None], out, 0.0)
    return out


def spot_position_errors(hmi_map, hmi_images, instants):
    """Angular error (deg) of the 3 largest spot groups at
    2026-08-12 18:00 UTC: composite-rendered disc vs the real
    HMI image of that instant (matched by heliographic place)."""
    target = datetime(2026, 8, 12, 18, 0, tzinfo=timezone.utc)
    idx = min(range(len(instants)), key=lambda i: abs((instants[i] - target).total_seconds()))
    real_img, geom, _p, b0_deg, l0_deg = hmi_images[idx]
    synth_big = render_disc_from_map(hmi_map, geom, b0_deg, l0_deg, real_img.shape[:2])
    # Top-4 real groups matched against ALL synth groups: the
    # 2026-08-12 18:00 disc holds one spot that emerged within
    # the previous day (absent from the most-central composite
    # samples and from 2026-08-09/11 sources); it reports as
    # unmatched instead of silently matching a far group.
    real_spots = spot_groups(real_img, geom)[:4]
    synth_spots = spot_groups(synth_big, geom)
    errors = []
    for rs in real_spots:
        rh = heliographic_of_pixel(rs["px"][0], rs["px"][1], geom, b0_deg, l0_deg)
        best = None
        for ss in synth_spots:
            sh = heliographic_of_pixel(ss["px"][0], ss["px"][1], geom, b0_deg, l0_deg)
            if rh is None or sh is None:
                continue
            dlon = math.radians(abs(rh[0] - sh[0]))
            dlat = math.radians(rh[1] - sh[1])
            err = math.degrees(math.acos(max(-1.0, min(1.0,
                math.sin(math.radians(rh[1])) * math.sin(math.radians(sh[1]))
                + math.cos(math.radians(rh[1])) * math.cos(math.radians(sh[1])) * math.cos(dlon)))))
            if best is None or err < best:
                best = err
        if best is not None and best > 15.0:
            best = None
        errors.append({"real_px": rs["px"], "error_deg": best})
    matched = [e["error_deg"] for e in errors if e["error_deg"] is not None]
    return {"instant_utc": instants[idx].isoformat(), "spots": errors,
            "matched": len(matched), "max_error_deg": max(matched, default=None)}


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
            geom = disc_geometry(img, channel)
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

    hmi_map, hmi_cov = composite(hmi_images, 2048, 1024, equalise_hue=True)
    # 304 keeps real polar coronal-hole structure (row medians
    # legitimately vary at the poles); its acceptance limits are
    # the no-black-row/no-caption assertions inside composite.
    map304, cov304 = composite(img304_images, 1024, 512, mu_gate=0.20, max_dev=0.20)
    glow = radial_glow(img304_images)
    spot_errors = spot_position_errors(hmi_map, hmi_images, instants)
    print("spot position errors (deg):", spot_errors)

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
        "spot_position_errors": spot_errors,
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
