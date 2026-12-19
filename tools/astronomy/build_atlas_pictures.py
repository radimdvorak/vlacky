#!/usr/bin/env python3
"""Generate the 12 Celestial Atlas pictures (192x192 RGBA PNG) + manifest.

Uses only local repository assets (no downloads). Deterministic output.
Run from repo root:
    python tools/astronomy/build_atlas_pictures.py
"""
from __future__ import annotations

import hashlib
import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO = Path(__file__).resolve().parents[2]
TELESCOPE_DIR = REPO / "data" / "astronomy" / "telescope"
STAR_CATALOGS = [
    REPO / "data" / "astronomy" / "hyg_stars.bin",
    REPO / "data" / "astronomy" / "hyg_faint_stars.bin",
]
OUT_DIR = REPO / "data" / "astronomy" / "atlas"

OUT_SIZE = 192
SUPERSAMPLE = 3
CANVAS = OUT_SIZE * SUPERSAMPLE

# M45 (Pleiades) J2000 centre (matches scripts/astronomy/celestial_catalog.gd).
M45_RA_DEG = 56.85
M45_DEC_DEG = 24.117
M45_RADIUS_DEG = 1.0


def _sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _sha256_file(path: Path) -> str:
    return _sha256_bytes(path.read_bytes())


def _sphere(
    tex: np.ndarray,
    rad: float = 0.45,
    lon: float = 0.0,
    tilt: float = 0.0,
    light: tuple[float, float, float] = (-0.45, 0.38, 0.80),
    ambient: float = 0.34,
    diffuse: float = 0.82,
    rim_color: tuple[float, float, float] | None = None,
    rim_strength: float = 0.0,
) -> Image.Image:
    y, x = np.mgrid[0:CANVAS, 0:CANVAS]
    x = (x + 0.5) / CANVAS - 0.5
    y = 0.5 - (y + 0.5) / CANVAS
    nx = x / rad
    ny = y / rad
    r2 = nx * nx + ny * ny
    nz = np.sqrt(np.clip(1.0 - r2, 0.0, 1.0))

    c, s = math.cos(tilt), math.sin(tilt)
    xr = nx * c + ny * s
    yr = -nx * s + ny * c

    lat = np.arcsin(np.clip(yr, -1.0, 1.0))
    lo = np.arctan2(xr, nz) + lon

    h, w = tex.shape[:2]
    v = np.clip((0.5 - lat / math.pi) * h, 0.0, h - 1.001)
    u = ((lo / (2.0 * math.pi) + 0.5) % 1.0) * w

    # Bilinear sampling (cyclic in u) so planets stay smooth at 192 px.
    u0 = np.floor(u).astype(np.int32) % w
    u1 = (u0 + 1) % w
    v0 = np.floor(v).astype(np.int32)
    v1 = np.clip(v0 + 1, 0, h - 1)
    fu = (u - np.floor(u))[..., None]
    fv = (v - v0)[..., None]

    c00 = tex[v0, u0].astype(np.float32)
    c10 = tex[v0, u1].astype(np.float32)
    c01 = tex[v1, u0].astype(np.float32)
    c11 = tex[v1, u1].astype(np.float32)
    col = (c00 * (1.0 - fu) + c10 * fu) * (1.0 - fv) + (c01 * (1.0 - fu) + c11 * fu) * fv

    lvec = np.array(light, dtype=np.float32)
    lvec /= np.linalg.norm(lvec)
    shade = np.clip(nx * lvec[0] + ny * lvec[1] + nz * lvec[2], 0.0, 1.0)
    col = col * (ambient + diffuse * shade)[..., None]

    if rim_color is not None and rim_strength > 0.0:
        rim = np.power(np.clip(1.0 - nz, 0.0, 1.0), 3.0) * rim_strength * (0.35 + 0.65 * shade)
        col = col + np.array(rim_color, dtype=np.float32) * rim[..., None]

    alpha = np.clip((1.0 - np.sqrt(r2)) * rad * CANVAS / 1.5 + 0.5, 0.0, 1.0) * 255.0
    rgba = np.dstack([np.clip(col, 0.0, 255.0), alpha]).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def _load_tex(name: str) -> np.ndarray:
    return np.array(Image.open(TELESCOPE_DIR / f"{name}.png").convert("RGB"))


def _save(img: Image.Image, key: str) -> dict:
    out = img.resize((OUT_SIZE, OUT_SIZE), Image.Resampling.LANCZOS)
    path = OUT_DIR / f"{key}.png"
    out.save(path, "PNG", optimize=True)
    raw = path.read_bytes()
    return {
        "file": path.name,
        "width": OUT_SIZE,
        "height": OUT_SIZE,
        "png_bytes": len(raw),
        "png_sha256": _sha256_bytes(raw),
    }


def _build_earth_texture() -> np.ndarray:
    """Soft storybook equirectangular Earth with Europe and Africa facing +Z."""
    w, h = 1024, 512
    # Ocean gradient: deeper near poles, gentle cerulean near equator.
    yy = np.linspace(0.0, 1.0, h)[:, None]
    lat_fac = np.abs(yy - 0.5) * 2.0
    ocean = np.zeros((h, w, 3), dtype=np.float32)
    ocean[..., 0] = 46.0 + 18.0 * (1.0 - lat_fac)
    ocean[..., 1] = 108.0 + 28.0 * (1.0 - lat_fac)
    ocean[..., 2] = 178.0 + 22.0 * (1.0 - lat_fac)
    img = Image.fromarray(ocean.astype(np.uint8), "RGB")
    d = ImageDraw.Draw(img)

    def ll(lon_deg: float, lat_deg: float) -> tuple[float, float]:
        return ((lon_deg + 180.0) / 360.0 * w, (90.0 - lat_deg) / 180.0 * h)

    def poly(coords: list[tuple[float, float]], fill: tuple[int, int, int]) -> None:
        d.polygon([ll(lo, la) for lo, la in coords], fill=fill)

    green = (108, 166, 92)
    warm_green = (132, 174, 98)
    desert = (214, 192, 128)
    snow = (238, 244, 248)

    # Europe (facing us around lon 10..25 E, lat 38..60 N).
    poly([
        (-9, 37), (-9, 43), (-2, 48), (4, 52), (10, 55), (14, 54),
        (22, 56), (29, 60), (40, 62), (46, 52), (40, 44), (29, 41),
        (24, 38), (19, 40), (16, 45), (12, 44), (6, 43), (1, 41), (-5, 36),
    ], green)
    # Scandinavia.
    poly([(5, 59), (12, 65), (20, 70), (30, 69), (26, 62), (18, 59), (11, 58)], green)
    # British Isles.
    poly([(-6, 50), (-5, 55), (-2, 58), (1, 54), (1, 51)], warm_green)
    # Italy boot.
    poly([(11, 45), (14, 43), (17, 39), (15, 38), (12, 42)], warm_green)

    # Africa (clearly recognizable right below Europe!).
    poly([
        (-17, 15), (-13, 28), (-6, 35), (10, 36), (25, 32), (33, 31),
        (38, 20), (43, 12), (50, 11), (41, -2), (40, -14), (35, -24),
        (28, -33), (18, -34), (14, -22), (12, -6), (9, 4), (-2, 5), (-12, 7),
    ], warm_green)
    # Sahara warm band.
    poly([
        (-15, 19), (-11, 29), (-4, 33), (10, 33), (24, 30), (33, 29),
        (36, 20), (26, 15), (12, 16), (-2, 16),
    ], desert)
    # Mediterranean sea cutout so Europe and Africa separate cleanly.
    med_blue = (56, 122, 188)
    poly([(-6, 36), (0, 36), (4, 38), (9, 43), (14, 41), (18, 39), (24, 38), (28, 37), (35, 36), (35, 32), (25, 32), (18, 31), (10, 35), (2, 35)], med_blue)
    # Madagascar.
    poly([(44, -25), (47, -14), (50, -15), (47, -25)], warm_green)

    # Arabia & western Asia.
    poly([(35, 31), (48, 30), (59, 22), (53, 14), (44, 13), (38, 22)], desert)
    poly([(38, 34), (50, 40), (62, 58), (92, 68), (120, 62), (126, 40),
          (105, 22), (85, 20), (74, 8), (66, 24), (55, 28), (44, 33)], green)

    # Greenland & Americas peeking at the limbs.
    poly([(-52, 60), (-42, 72), (-22, 81), (-18, 70), (-34, 62)], snow)
    poly([(-125, 50), (-90, 58), (-62, 48), (-78, 30), (-96, 18), (-110, 26)], green)
    poly([(-80, 10), (-58, 5), (-35, -6), (-42, -24), (-56, -42), (-70, -52), (-74, -20)], warm_green)

    # Soft polar ice caps.
    d.rectangle((0, 0, w, 28), fill=snow)
    d.rectangle((0, h - 34, w, h), fill=snow)

    # Gentle soft blur so continents read naturally at thumbnail sizes.
    img = img.filter(ImageFilter.GaussianBlur(radius=4.5))

    # Light atmospheric cloud wisps (deterministic ellipses).
    clouds = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    cd = ImageDraw.Draw(clouds)
    wisps = [
        (420, 145, 560, 172, 115),
        (510, 200, 610, 220, 95),
        (440, 275, 535, 298, 105),
        (560, 320, 675, 344, 90),
        (360, 195, 455, 214, 85),
        (600, 165, 700, 186, 90),
    ]
    for x0, y0, x1, y1, a in wisps:
        cd.ellipse((x0, y0, x1, y1), fill=(250, 252, 255, a))
    clouds = clouds.filter(ImageFilter.GaussianBlur(radius=8.0))
    base = img.convert("RGBA")
    base.alpha_composite(clouds)
    return np.array(base.convert("RGB"))


def _build_uranus_texture() -> np.ndarray:
    """Pale aqua-cyan ice giant with subtle bands and a soft polar brightening."""
    h, w = 256, 512
    lat = np.linspace(1.0, -1.0, h)[:, None]  # +1 north pole, -1 south pole
    band = 0.08 * np.sin(lat * 8.0) + 0.045 * np.cos(lat * 4.5)
    polar = np.power(np.clip((lat - 0.15) / 0.85, 0.0, 1.0), 1.8) * 0.28
    r = 136.0 + 36.0 * (1.0 - np.abs(lat) * 0.3) + 22.0 * band + 185.0 * polar
    g = 202.0 + 26.0 * (1.0 - np.abs(lat) * 0.25) + 18.0 * band + 130.0 * polar
    b = 216.0 + 18.0 * (1.0 - np.abs(lat) * 0.2) + 14.0 * band + 95.0 * polar
    rgb = np.stack([r, g, b], axis=-1) * np.ones((1, w, 1))
    return np.clip(rgb, 0.0, 255.0).astype(np.uint8)


def _build_neptune_texture() -> np.ndarray:
    """Soft deep cobalt-blue ice giant with subtle zonal bands."""
    h, w = 256, 512
    lat = np.linspace(1.0, -1.0, h)[:, None]
    band = 0.07 * np.sin(lat * 11.0 + 0.4) + 0.04 * np.cos(lat * 6.0)
    r = 66.0 + 28.0 * (1.0 - np.abs(lat) * 0.6) + 42.0 * band
    g = 110.0 + 36.0 * (1.0 - np.abs(lat) * 0.5) + 48.0 * band
    b = 208.0 + 28.0 * (1.0 - np.abs(lat) * 0.4) + 32.0 * band
    rgb = np.stack([r, g, b], axis=-1) * np.ones((1, w, 1))
    return np.clip(rgb, 0.0, 255.0).astype(np.uint8)


def _build_saturn() -> Image.Image:
    tx = _load_tex("saturn").astype(np.float32)
    tx *= 152.0 / max(1.0, float(tx.mean()))
    tilt = 0.36
    rad = 0.245
    globe = _sphere(tx, rad=rad, tilt=tilt, ambient=0.38, diffuse=0.78)
    rg = np.array(Image.open(TELESCOPE_DIR / "saturn_ring.png").convert("RGBA"))[32]

    y, x = np.mgrid[0:CANVAS, 0:CANVAS]
    x = (x + 0.5) / CANVAS - 0.5
    y = 0.5 - (y + 0.5) / CANVAS
    c, s = math.cos(tilt), math.sin(tilt)
    xr = x * c + y * s
    yr = (-x * s + y * c) / 0.36
    q = np.hypot(xr, yr) / rad
    # Map ring inner..outer cleanly onto the shipped strip (alpha_first_u ~0.053).
    r_in, r_out = 1.24, 2.02
    u = np.clip((q - r_in) / (r_out - r_in), 0.0, 1.0)
    idx = np.clip((0.053 + u * (1.0 - 0.053)) * (rg.shape[0] - 1), 0, rg.shape[0] - 1).astype(np.int32)
    ring = rg[idx].copy()
    mask = (q >= r_in) & (q <= r_out)
    ring[~mask] = 0
    # Slight brightness lift so rings read gently against dark blue tiles.
    ring_rgb = np.clip(ring[..., :3].astype(np.float32) * 1.25, 0.0, 255.0).astype(np.uint8)
    ring[..., :3] = ring_rgb

    far = ring.copy()
    far[yr < 0.0] = 0
    near = ring.copy()
    near[yr >= 0.0] = 0

    im = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    im.alpha_composite(Image.fromarray(far, "RGBA"))
    im.alpha_composite(globe)
    im.alpha_composite(Image.fromarray(near, "RGBA"))
    return im


def _build_sun() -> Image.Image:
    im = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = cy = CANVAS * 0.5
    # 12 warm tapered rays.
    for k in range(12):
        a = k * math.pi / 6.0
        def pt(r: float, da: float) -> tuple[float, float]:
            return (cx + math.cos(a + da) * r * CANVAS, cy + math.sin(a + da) * r * CANVAS)
        d.polygon([pt(0.32, -0.14), pt(0.47, 0.0), pt(0.32, 0.14)], fill=(246, 174, 62, 255))
    # Subtle soft shading on the central disc.
    y, x = np.mgrid[0:CANVAS, 0:CANVAS]
    dx = (x + 0.5) / CANVAS - 0.5
    dy = (y + 0.5) / CANVAS - 0.5
    rr = np.hypot(dx, dy) / 0.305
    disc = np.zeros((CANVAS, CANVAS, 4), dtype=np.uint8)
    hl = np.clip(1.0 - np.hypot(dx + 0.06, dy + 0.06) / 0.36, 0.0, 1.0)
    disc[..., 0] = np.clip(255.0, 0, 255).astype(np.uint8)
    disc[..., 1] = np.clip(198.0 + 38.0 * hl, 0, 255).astype(np.uint8)
    disc[..., 2] = np.clip(74.0 + 70.0 * hl, 0, 255).astype(np.uint8)
    disc[..., 3] = (np.clip((1.0 - rr) * 0.305 * CANVAS / 1.5 + 0.5, 0.0, 1.0) * 255.0).astype(np.uint8)
    im.alpha_composite(Image.fromarray(disc, "RGBA"))
    return im


def _build_polaris() -> Image.Image:
    im = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    glow = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    cx = cy = CANVAS * 0.5
    gd.ellipse((cx - CANVAS * 0.22, cy - CANVAS * 0.22, cx + CANVAS * 0.22, cy + CANVAS * 0.22),
               fill=(255, 244, 204, 115))
    glow = glow.filter(ImageFilter.GaussianBlur(radius=CANVAS * 0.06))
    im.alpha_composite(glow)
    d = ImageDraw.Draw(im)
    pts = []
    for k in range(8):
        a = -math.pi * 0.5 + k * math.pi / 4.0
        r = 0.45 if k % 2 == 0 else 0.11
        pts.append((cx + math.cos(a) * r * CANVAS, cy + math.sin(a) * r * CANVAS))
    d.polygon(pts, fill=(248, 241, 214, 255))
    # Tiny bright core dot.
    cr = CANVAS * 0.065
    d.ellipse((cx - cr, cy - cr, cx + cr, cy + cr), fill=(255, 254, 246, 255))
    return im


def _read_ast1_cone(ra0_deg: float, dec0_deg: float, radius_deg: float) -> list[tuple[float, float, float]]:
    """Returns [(east_deg, north_deg, vmag), ...] for stars in the cone."""
    ra0 = math.radians(ra0_deg)
    dec0 = math.radians(dec0_deg)
    cos_dec0 = math.cos(dec0)
    sin_dec0 = math.sin(dec0)
    cos_rad = math.cos(math.radians(radius_deg))
    c0 = (cos_dec0 * math.cos(ra0), cos_dec0 * math.sin(ra0), sin_dec0)
    out: list[tuple[float, float, float]] = []
    for path in STAR_CATALOGS:
        if not path.exists():
            continue
        buf = path.read_bytes()
        if len(buf) < 16 or buf[:4] != b"AST1":
            continue
        version, count = struct.unpack_from("<II", buf, 4)
        if version != 1:
            continue
        for i in range(count):
            off = 16 + i * 16
            ra, dec, vmag_m, _bv_m, _hr, _flags = struct.unpack_from("<ffhhHH", buf, off)
            cd = math.cos(dec)
            sx, sy, sz = cd * math.cos(ra), cd * math.sin(ra), math.sin(dec)
            if sx * c0[0] + sy * c0[1] + sz * c0[2] < cos_rad:
                continue
            # Tangent-plane offsets in degrees (east positive left on sky -> flip x).
            dra = (ra - ra0 + math.pi) % (2.0 * math.pi) - math.pi
            east_deg = math.degrees(dra * cos_dec0)
            north_deg = math.degrees(dec - dec0)
            out.append((east_deg, north_deg, vmag_m / 1000.0))
    out.sort(key=lambda item: item[2])
    return out


def _build_pleiades() -> tuple[Image.Image, int]:
    stars = _read_ast1_cone(M45_RA_DEG, M45_DEC_DEG, M45_RADIUS_DEG)
    im = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    glow = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    d = ImageDraw.Draw(im)

    # Fit brightest stars comfortably inside the frame with padding.
    max_extent = max(max(abs(e), abs(n)) for e, n, _m in stars[:12]) if stars else 0.7
    scale = (0.39 * CANVAS) / max(0.35, max_extent)
    cx = cy = CANVAS * 0.5

    # Faint soft blue nebulosity behind the brightest cluster members.
    for e, n, m in stars[:8]:
        px = cx - e * scale
        py = cy - n * scale
        hr = CANVAS * (0.11 if m < 3.5 else 0.075)
        gd.ellipse((px - hr, py - hr, px + hr, py + hr), fill=(150, 198, 255, 78))
    glow = glow.filter(ImageFilter.GaussianBlur(radius=CANVAS * 0.036))
    im.alpha_composite(glow)

    # Draw faintest first so bright members sit crisp on top.
    for e, n, m in reversed(stars):
        if m > 6.8:
            continue
        px = cx - e * scale
        py = cy - n * scale
        if m <= 3.2:
            r = CANVAS * 0.042
            col = (238, 246, 255, 255)
        elif m <= 4.3:
            r = CANVAS * 0.031
            col = (214, 232, 255, 255)
        elif m <= 5.6:
            r = CANVAS * 0.021
            col = (190, 214, 248, 235)
        else:
            r = CANVAS * 0.013
            col = (168, 196, 238, 185)
        d.ellipse((px - r, py - r, px + r, py + r), fill=col)
    return im, len(stars)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    files: list[dict] = []

    # Sun.
    info = _save(_build_sun(), "sun")
    info["source"] = "Procedural (own work)"
    info["license"] = "Own work (Vláčky repository)"
    files.append(info)

    # Planets from shipped Solar System Scope telescope textures.
    sss_license = "CC BY 4.0 (Solar System Scope / INOVE; derived from data/astronomy/telescope/)"
    for body, gain in [("mercury", 1.85), ("venus", 1.35), ("mars", 1.65), ("jupiter", 1.35)]:
        src_path = TELESCOPE_DIR / f"{body}.png"
        tx = _load_tex(body).astype(np.float32)
        tx *= min(gain, 152.0 / max(1.0, float(tx.mean())))
        rim = (195.0, 175.0, 145.0) if body == "venus" else None
        info = _save(_sphere(tx, rim_color=rim, rim_strength=0.14 if rim else 0.0), body)
        info["source"] = f"data/astronomy/telescope/{body}.png"
        info["source_sha256"] = _sha256_file(src_path)
        info["license"] = sss_license
        files.append(info)

    # Earth (painted procedural globe with Europe/Africa facing us).
    info = _save(
        _sphere(_build_earth_texture(), lon=0.22, tilt=-0.18, ambient=0.38, diffuse=0.80,
                rim_color=(120, 195, 255), rim_strength=0.22),
        "earth",
    )
    info["source"] = "Procedural (own work; Europe/Africa stylized map)"
    info["license"] = "Own work (Vláčky repository)"
    files.append(info)

    # Saturn with rings.
    sat_src = TELESCOPE_DIR / "saturn.png"
    ring_src = TELESCOPE_DIR / "saturn_ring.png"
    info = _save(_build_saturn(), "saturn")
    info["source"] = "data/astronomy/telescope/saturn.png + saturn_ring.png"
    info["source_sha256"] = _sha256_file(sat_src)
    info["ring_source_sha256"] = _sha256_file(ring_src)
    info["license"] = sss_license
    files.append(info)

    # Uranus (tilted ~98 deg with faint polar brightening).
    info = _save(
        _sphere(_build_uranus_texture(), tilt=math.radians(98.0), ambient=0.40, diffuse=0.76,
                rim_color=(180, 240, 248), rim_strength=0.16),
        "uranus",
    )
    info["source"] = "Procedural (own work)"
    info["license"] = "Own work (Vláčky repository)"
    files.append(info)

    # Neptune.
    info = _save(
        _sphere(_build_neptune_texture(), tilt=math.radians(28.0), ambient=0.38, diffuse=0.80,
                rim_color=(120, 170, 255), rim_strength=0.18),
        "neptune",
    )
    info["source"] = "Procedural (own work)"
    info["license"] = "Own work (Vláčky repository)"
    files.append(info)

    # Moon (NASA SVS CGI Moon Kit, Public Domain).
    moon_src = TELESCOPE_DIR / "moon.png"
    mtx = _load_tex("moon").astype(np.float32)
    mtx *= min(1.9, 150.0 / max(1.0, float(mtx.mean())))
    info = _save(_sphere(mtx, lon=0.0, ambient=0.36, diffuse=0.80), "moon")
    info["source"] = "data/astronomy/telescope/moon.png"
    info["source_sha256"] = _sha256_file(moon_src)
    info["license"] = "Public Domain (NASA Scientific Visualization Studio, SVS 4720)"
    files.append(info)

    # Polaris (painted 4-point compass star).
    info = _save(_build_polaris(), "polaris")
    info["source"] = "Procedural (own work)"
    info["license"] = "Own work (Vláčky repository)"
    files.append(info)

    # Pleiades (true relative positions from HYG catalogs in repo).
    m45_img, star_count = _build_pleiades()
    info = _save(m45_img, "pleiades")
    info["source"] = "data/astronomy/hyg_stars.bin + hyg_faint_stars.bin (cone 1 deg around J2000 56.85, +24.117)"
    info["catalog_stars_in_cone"] = star_count
    info["license"] = "HYG v4.1 catalog data (CC BY-SA 4.0) rendered as own work"
    files.append(info)

    manifest = {
        "format": "Celestial Atlas thumbnails (192x192 RGBA PNG, mipmaps enabled on import, lazy-loaded in Planetarium)",
        "generator": "tools/astronomy/build_atlas_pictures.py",
        "size": [OUT_SIZE, OUT_SIZE],
        "supersample": SUPERSAMPLE,
        "notes": "Deterministic local build with no downloads. See data/astronomy/telescope/TELESCOPE_MANIFEST.json for upstream source records.",
        "files": files,
    }
    manifest_path = OUT_DIR / "ATLAS_MANIFEST.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Generated {len(files)} atlas pictures + manifest in {OUT_DIR}")


if __name__ == "__main__":
    main()
