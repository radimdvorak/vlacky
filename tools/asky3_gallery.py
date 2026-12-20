#!/usr/bin/env python3
"""Gallery for the Astronomical Sky III captures: reads metadata.json
(written by tools/asky3_capture.gd) from the TEMP renders folder,
annotates clean planet shots with diagnostic circles/labels at the
projected pixel positions (pure PIL, no production planetarium),
builds the evening-to-night timelapse GIF, runs pixel checks and
writes one self-contained gallery.html next to the renders.

Usage:
  python tools/asky3_gallery.py [--renders <folder>]
      [--baseline <folder-of-0.39.0-shots>]
Default renders folder: %TEMP%\\vlacky-asky3-renders; the 0.39.0
comparison shots default to <renders>\\baseline039. Pixel checks are
written to checks.json and summarized in the gallery; the exit code
is 1 when any check FAILs. Re-running overwrites the annotated
copies, the GIF, checks.json and gallery.html in place.
"""
import argparse
import hashlib
import html
import json
import math
import os
import re
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageStat

IMAGE_W, IMAGE_H = 1600, 900
FONT_PATHS = [r"C:\Windows\Fonts\arial.ttf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]

PLANET_NAMES = {
    "mercury": "Merkur", "venus": "Venuše", "mars": "Mars",
    "jupiter": "Jupiter", "saturn": "Saturn",
    "uranus": "Uran", "neptune": "Neptun",
}
# Gentle tints mirrored from scripts/astronomy/planets.gd.
PLANET_COLORS = {
    "mercury": (217, 207, 194), "venus": (255, 241, 214),
    "mars": (207, 133, 99), "jupiter": (234, 217, 184),
    "saturn": (230, 210, 154), "uranus": (169, 205, 234),
    "neptune": (143, 180, 232),
}

MW_ORDER = [
    ("mw_spring_new", "Jaro — nov"),
    ("mw_summer_new", "Léto — nov"),
    ("mw_autumn_new", "Podzim — nov"),
    ("mw_winter_new", "Zima — nov"),
    ("mw_summer_full", "Léto — úplněk (stejná kamera)"),
    ("mw_summer_twilight", "Večerní soumrak — vynořování"),
]
MW_STYLE_ORDER = ["mw_summer_style_a", "mw_summer_style_b", "mw_summer_style_c"]
PLANET_ORDER = [
    "planets_venus_morning", "planets_venus_evening", "planets_mercury",
    "planets_mars", "planets_jupiter", "planets_saturn",
    "planets_conjunction_venus_jupiter",
]
ATMOSPHERE_ORDER = [
    "atmosphere_summer_mw", "atmosphere_winter", "atmosphere_cab",
    "atmosphere_village", "atmosphere_lake",
    "atmosphere_fog", "atmosphere_rain", "atmosphere_snow",
]
BASELINE_ORDER = ["base_summer_new", "base_evening_venus", "base_cab_night"]


def get_font(size: int) -> ImageFont.ImageFont:
    for path in FONT_PATHS:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def _real_path(path: Path | str) -> Path:
    """Fully normalized absolute path: '..' collapsed and symlinks
    resolved (os.path.realpath), unlike a lexical prefix check."""
    return Path(os.path.realpath(str(path)))


def _is_within(path: Path, root: Path) -> bool:
    try:
        _real_path(path).relative_to(_real_path(root))
        return True
    except ValueError:
        return False


def _temp_root_raw() -> str:
    return os.environ.get("TEMP") or os.environ.get("TMP") or ""


def _temp_root_path() -> Path:
    """The %TEMP% root every gallery write must stay under."""
    raw = _temp_root_raw()
    if not raw.strip():
        raise ValueError("proměnná TEMP ani TMP není nastavena; výstup galerie patří do %TEMP%")
    return Path(raw)


def _same_path(a: Path, b: Path) -> bool:
    left, right = str(a), str(b)
    if os.name == "nt":
        left, right = left.casefold(), right.casefold()
    return left == right


def _assert_safe_write_target(path: Path, temp_root: Path) -> Path:
    """The one gate before EVERY gallery write (review 4): checks.json,
    gallery.html, the GIF, annotated PNGs and baseline copies.

    Verifies with os.path.realpath that both the target and its parent
    resolve inside the real %TEMP% root, and refuses any symlink or
    junction segment at or below %TEMP%: the final path itself, every
    parent segment (os.path.islink / Path.is_symlink), and every
    segment whose realpath deviates from the expected real location
    (which also catches junctions, whose islink reporting varies).
    Returns the real target path to write to; raises ValueError on
    refusal (fail closed, nothing is written)."""
    path = Path(path)
    if os.path.islink(str(path)) or path.is_symlink():
        raise ValueError(f"cílový soubor je symlink/junction, zápis odmítnut: {path}")
    real_root = Path(os.path.realpath(str(temp_root)))
    real_path = Path(os.path.realpath(str(path)))
    real_parent = Path(os.path.realpath(str(path.parent)))
    for label, candidate in (("cílová cesta", real_path), ("rodičovská cesta", real_parent)):
        if candidate != real_root and real_root not in candidate.parents:
            raise ValueError(f"{label} mimo %TEMP% ({real_root}): {candidate}")
    lexical = Path(os.path.normpath(os.path.abspath(str(path))))
    lexical_root = Path(os.path.normpath(os.path.abspath(str(temp_root))))
    try:
        rel = lexical.relative_to(lexical_root)
    except ValueError:
        rel = None
    if rel is not None:
        probe = lexical_root
        for part in rel.parts:
            probe = probe / part
            if os.path.islink(str(probe)) or probe.is_symlink():
                raise ValueError(f"segment cesty je symlink/junction, zápis odmítnut: {probe}")
            expected = real_root / probe.relative_to(lexical_root)
            actual = Path(os.path.realpath(str(probe)))
            if not _same_path(actual, expected):
                raise ValueError(
                    f"segment cesty je přesměrován (symlink/junction), zápis odmítnut: {probe} -> {actual}")
    return real_path


def _dev_user_root(repo_root: Path, appdata: str) -> Path | None:
    """Development user:// folder (%APPDATA%/<name>) from the .editor
    override in project.godot; exported builds never use it, but gallery
    outputs must stay out of it just like the release user://."""
    if not appdata:
        return None
    try:
        text = (repo_root / "project.godot").read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return None
    enabled = re.search(r'config/use_custom_user_dir\.editor=(\w+)', text)
    name = re.search(r'config/custom_user_dir_name\.editor="([^"]+)"', text)
    if not enabled or enabled.group(1) != "true" or not name:
        return None
    return Path(appdata) / name.group(1)


def validate_output_paths(renders: Path, baseline: Path | None) -> str | None:
    """Refuse output folders outside %TEMP% (review 3): renders and
    galleries belong to %TEMP%, and the check runs on the real
    normalized path (realpath: '..' and symlinks resolved), so a
    TEMP-prefixed path that escapes via '..' or a junction fails.
    TEMP unset/empty refuses outright; user:// and res:// refuse."""
    temp_raw = _temp_root_raw()
    if not temp_raw.strip():
        return "proměnná TEMP ani TMP není nastavena; výstup galerie patří do %TEMP%"
    temp_root = _real_path(temp_raw)
    repo_root = _real_path(Path(__file__).resolve().parent.parent)
    appdata = os.environ.get("APPDATA", "")
    user_root = (Path(appdata) / "Godot" / "app_userdata") if appdata else None
    dev_root = _dev_user_root(repo_root, appdata)
    for label, folder in (("--renders", renders), ("--baseline", baseline)):
        if folder is None:
            continue
        text = str(folder).replace("\\", "/")
        if text.startswith(("user://", "res://", "file://")):
            return f"{label} nesmí ukazovat do user:// ani res://: {folder}"
        real = _real_path(folder)
        try:
            real.relative_to(repo_root)
            return f"{label} nesmí ukazovat do checkoutu projektu: {folder}"
        except ValueError:
            pass
        if user_root is not None and _is_within(real, user_root):
            return f"{label} nesmí ukazovat do user:// (Godot app_userdata): {folder}"
        if dev_root is not None and _is_within(real, dev_root):
            return f"{label} nesmí ukazovat do development user:// (Vláčky-dev): {folder}"
        if real != temp_root and not _is_within(real, temp_root):
            return f"{label} musí ležet pod %TEMP% ({temp_root}): {folder}"
    try:
        _assert_safe_write_target(renders, Path(temp_raw))
    except ValueError as exc:
        return str(exc)
    return None


def _baseline_copy_name(path: Path, source_root: Path | None) -> str:
    """Unambiguous copy name for an external baseline shot (review 4):
    derived from the shot's path RELATIVE to the baseline folder plus
    a short hash of that relative path, so two subfolders holding a
    file with the same name never collide in renders/baseline039
    (the old plain path.name copy silently overwrote one twin with
    the other, while the pixel check read the verified original)."""
    rel_text = None
    if source_root is not None:
        try:
            rel_text = path.resolve().relative_to(source_root.resolve()).as_posix()
        except ValueError:
            rel_text = None
    if rel_text is None:
        rel_text = path.resolve().as_posix()
    digest = hashlib.sha1(rel_text.encode("utf-8")).hexdigest()[:8]
    return f"{path.stem}__{digest}{path.suffix}"


def display_rel(renders: Path, path: Path, copy_to: Path | None = None,
                source_root: Path | None = None,
                temp_root: Path | None = None) -> str:
    """Path usable from gallery.html: relative inside the renders
    folder, or — for an external baseline folder — a copy placed
    under renders/baseline039 (never a relative_to crash). The copy
    target passes _assert_safe_write_target before every write and
    carries the unambiguous _baseline_copy_name (review 4)."""
    try:
        return path.resolve().relative_to(renders.resolve()).as_posix()
    except ValueError:
        pass
    if copy_to is not None and path.exists():
        dest = copy_to / _baseline_copy_name(path, source_root)
        root = temp_root if temp_root is not None else _temp_root_path()
        _assert_safe_write_target(dest, root)
        copy_to.mkdir(parents=True, exist_ok=True)
        dest = _assert_safe_write_target(dest, root)
        if path.resolve() != dest.resolve():
            shutil.copy2(path, dest)
        return dest.resolve().relative_to(renders.resolve()).as_posix()
    return Path(os.path.relpath(path, renders)).as_posix()


def _azimuth_of(text: str) -> int | None:
    match = re.search(r"az(?:imut)?[^\d\-]*(-?\d+)", text or "")
    return int(match.group(1)) if match else None


def _planet_pose_pitch(alt_deg: float) -> float:
    """Cab pitch of the capture tool's planet pose (_pose_planet in
    tools/asky3_capture.gd): aimed at the planet, dropped by
    22/13/4 deg depending on its altitude band."""
    drop = 22.0 if alt_deg > 35.0 else (13.0 if alt_deg > 20.0 else 4.0)
    return max(0.0, min(55.0, alt_deg - drop))


def _pitch_of(text: str) -> float | None:
    """Camera pitch (deg) recorded in a camera description, or None
    when the text carries no pitch. Explicit pitch wording wins
    ('náklon/pitch N°', 'vodorovně' = level); a planet-aimed cab
    description ('míří na Venuši (az …, výška A°)') records the
    planet altitude instead, so the pitch is reconstructed with the
    capture tool's _pose_planet drop rule above. The planet altitude
    itself is never compared as if it were the pitch."""
    t = text or ""
    match = re.search(r"(?:náklon|pitch)[^\d\-]*(-?\d+(?:[.,]\d+)?)", t, re.I)
    if match:
        return float(match.group(1).replace(",", "."))
    if re.search(r"vodorovn", t, re.I):
        return 0.0
    match = re.search(r"míří na[^)]*výška[^\d\-]*(-?\d+(?:[.,]\d+)?)", t, re.I)
    if match:
        return _planet_pose_pitch(float(match.group(1).replace(",", ".")))
    return None


def _forward_of(entry: dict) -> tuple[float, float, float] | None:
    """Normalized recorded camera_forward [x, y, z], or None when the
    entry carries no usable numeric forward (missing, wrong shape,
    non-finite or zero vector — legacy 0.39.0 baseline records)."""
    fwd = entry.get("camera_forward") if isinstance(entry, dict) else None
    if not isinstance(fwd, (list, tuple)) or len(fwd) != 3:
        return None
    if any(isinstance(v, bool) or not isinstance(v, (int, float))
           or not math.isfinite(float(v)) for v in fwd):
        return None
    x, y, z = (float(v) for v in fwd)
    norm = math.sqrt(x * x + y * y + z * z)
    if norm <= 0.0:
        return None
    return (x / norm, y / norm, z / norm)


def _numeric_pitch_of(entry: dict) -> float | None:
    """Recorded numeric camera_pitch_deg, or None when absent/unusable."""
    value = entry.get("camera_pitch_deg") if isinstance(entry, dict) else None
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    pitch = float(value)
    return pitch if math.isfinite(pitch) else None


def _forward_angle_deg(a: tuple[float, float, float],
                       b: tuple[float, float, float]) -> float:
    dot = max(-1.0, min(1.0, a[0] * b[0] + a[1] * b[1] + a[2] * b[2]))
    return math.degrees(math.acos(dot))


def camera_match(old: dict, new: dict) -> bool:
    """Strict baseline camera pairing (review 5): BOTH records must carry
    numeric `camera_forward` vectors within 0.5 deg (and `camera_pitch_deg`
    within 0.5 deg when present on both). Text-only or shared-name guesses
    fail closed so mismatched cameras can never slip past."""
    fwd_a, fwd_b = _forward_of(old), _forward_of(new)
    if fwd_a is None or fwd_b is None:
        return False
    if _forward_angle_deg(fwd_a, fwd_b) > 0.5:
        return False
    pitch_num_a, pitch_num_b = _numeric_pitch_of(old), _numeric_pitch_of(new)
    if (pitch_num_a is not None and pitch_num_b is not None
            and abs(pitch_num_a - pitch_num_b) > 0.5):
        return False
    return True


def _scene_core(scene) -> str:
    """Scene identity without the tool attribution in parentheses:
    'husta vesnice 49N 16E (asky3_baseline039, main 0.39.0)' and
    'husta vesnice 49N 16E (tools/asky3_capture.gd)' are the same
    recorded scene shot by different tools."""
    text = " ".join(str(scene or "").split())
    core = text.split(" (", 1)[0].strip()
    return core.casefold()


def _valid_jd(value) -> float | None:
    """A recorded Julian date worth comparing: a finite, non-zero
    number. Missing values (None) and placeholder 0.0 never pair."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    jd = float(value)
    if not math.isfinite(jd) or jd == 0.0:
        return None
    return jd


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def dict_shots(raw) -> dict:
    """Only well-formed shot records (dict entries) participate;
    anything else in metadata.json is ignored, never repaired by
    guessing a filename."""
    if not isinstance(raw, dict):
        return {}
    return {str(k): v for k, v in raw.items() if isinstance(v, dict)}


def metadata_shot_path(root: Path, shots: dict, name: str) -> Path | None:
    """The one verified file path of a shot: taken exclusively from
    the recorded 'file' field of its metadata record, normalized
    with realpath and required to lie inside the renders/baseline
    root and to exist as a file. No '<name>.png' fallback — orphan
    PNGs from older runs are never picked up by filename (review 3)."""
    entry = shots.get(name)
    if not isinstance(entry, dict):
        return None
    rel = entry.get("file")
    if not isinstance(rel, str) or not rel.strip():
        return None
    if rel.replace("\\", "/").startswith(("user://", "res://", "/")) or (
            len(rel) > 1 and rel[1] == ":"):
        return None
    candidate = _real_path(root / rel)
    if not _is_within(candidate, root):
        return None
    return candidate if candidate.is_file() else None


def shot_path(renders: Path, shots: dict, name: str) -> Path | None:
    return metadata_shot_path(renders, shots, name)


def baseline_pair_paths(renders: Path, shots: dict, baseline_dir: Path,
                        baseline_shots: dict, name: str) -> tuple[Path | None, Path | None]:
    """The ONE verified (old, new) path pair of a baseline shot, taken
    exclusively from both sides' metadata.json records (review 4):
    the pixel parity check and the HTML pair both consume exactly
    these paths — the HTML copy is derived from the same verified
    old path, never from a filename guessed in the baseline folder."""
    return (metadata_shot_path(baseline_dir, baseline_shots, name),
            shot_path(renders, shots, name))


def sky_mean(path: Path) -> float:
    """Mean luminance of the central upper sky band (band region)."""
    im = Image.open(path).convert("L")
    w, h = im.size
    crop = im.crop((w // 4, int(h * 0.02), 3 * w // 4, int(h * 0.45)))
    return ImageStat.Stat(crop).mean[0]


def lum_stats(path: Path) -> tuple[float, float]:
    im = Image.open(path).convert("L").resize((160, 90))
    stat = ImageStat.Stat(im)
    return stat.mean[0], stat.extrema[0][1]


def scaled_pixel(entry: dict, planet: dict) -> tuple[float, float] | None:
    pixel = planet.get("pixel")
    if not pixel:
        return None
    vw, vh = (entry.get("viewport_size") or [IMAGE_W, IMAGE_H])
    return pixel["x"] * IMAGE_W / float(vw), pixel["y"] * IMAGE_H / float(vh)


def planet_checkable(entry: dict) -> bool:
    """Posed planet shots only: the camera was aimed at the planet(s),
    so a bright disc must sit at the projected position. Incidental
    in-frame planets in overview/cab atmosphere shots may be occluded
    by houses -- the metadata projection knows no scenery occlusion
    (e.g. Saturn alt 3 deg behind the house row in atmosphere_cab,
    whose twin base_cab_night only "passed" on a lit-window pixel)."""
    group = str(entry.get("group", ""))
    stem = Path(str(entry.get("file", ""))).stem
    return group in ("planets", "timelapse") or stem == "base_evening_venus"


def annotatable(entry: dict) -> list[dict]:
    """Planets the gallery may mark: projected inside the frame and
    geometrically above the apparent horizon."""
    out = []
    for planet in entry.get("planets", []):
        if not planet.get("in_frame"):
            continue
        if scaled_pixel(entry, planet) is None:
            continue
        if float(planet.get("alt_apparent_deg", -90.0)) <= -0.5:
            continue
        out.append(planet)
    return out


def annotate(src: Path, entry: dict, temp_root: Path | None = None,
             out_path: Path | None = None) -> Path | None:
    """Diagnostic copy with a ring + label per annotatable planet.
    The source is a verified metadata path (main only passes those);
    the annotated copy preserves the raw `renders` prefix when passed via
    `out_path` and passes _assert_safe_write_target (reviews 4-5)."""
    if not planet_checkable(entry):
        return None
    planets = annotatable(entry)
    if not planets:
        return None
    im = Image.open(src).convert("RGB")
    draw = ImageDraw.Draw(im)
    font = get_font(20)
    small = get_font(17)
    radius = 17
    placed_labels: list[tuple[float, float, float, float]] = []
    for planet in planets:
        key = str(planet.get("body_key", ""))
        x, y = scaled_pixel(entry, planet)
        color = PLANET_COLORS.get(key, (255, 255, 255))
        draw.ellipse([x - radius, y - radius, x + radius, y + radius],
                     outline=color, width=3)
        draw.ellipse([x - 2, y - 2, x + 2, y + 2], fill=color)
        name = PLANET_NAMES.get(key, key)
        line1 = f'{name} {float(planet["vmag"]):+.1f} mag'.replace(".", ",")
        line2 = "alt %.0f° az %.0f° · elong %.0f°" % (
            float(planet["alt_deg"]), float(planet["az_deg"]),
            float(planet["elongation_deg"]))
        lines = [(line1, font), (line2, small)]
        tx = min(max(x + radius + 8, 6), IMAGE_W - 230)
        block_w = max(draw.textlength(text, font=fnt) for text, fnt in lines)
        block_h = 52.0
        ty0 = max(y - radius - 6, 4)
        # Stagger labels of close planets (e.g. a conjunction) so their
        # text blocks do not overlap each other.
        for _ in range(8):
            if ty0 + block_h > IMAGE_H - 4:
                ty0 = max(IMAGE_H - 4 - block_h, 4)
            if not any(tx < bx + bw and bx < tx + block_w
                       and ty0 < by + bh and by < ty0 + block_h
                       for bx, by, bw, bh in placed_labels):
                break
            ty0 += block_h + 4
        placed_labels.append((tx, ty0, block_w, block_h))
        for i, (text, fnt) in enumerate(lines):
            ty = ty0 + i * 24
            draw.text((tx + 1, ty + 1), text, fill=(0, 0, 0), font=fnt)
            draw.text((tx, ty), text, fill=(255, 255, 255), font=fnt)
    out = out_path if out_path is not None else src.with_name(src.stem + "_annotated.png")
    root = temp_root if temp_root is not None else _temp_root_path()
    out = _assert_safe_write_target(out, root)
    im.save(out)
    return out


def planet_bright_check(path: Path, entry: dict, planet: dict) -> dict:
    """Bright-pixel evidence at the projected planet position."""
    x, y = scaled_pixel(entry, planet)
    im = Image.open(path).convert("L")
    w, h = im.size
    xi, yi = int(round(x * w / IMAGE_W)), int(round(y * h / IMAGE_H))
    box = im.crop((max(xi - 5, 0), max(yi - 5, 0),
                   min(xi + 6, w), min(yi + 6, h)))
    peak = max(box.getdata())
    ring = im.crop((max(xi - 16, 0), max(yi - 16, 0),
                    min(xi + 17, w), min(yi + 17, h)))
    ring_px = sorted(ring.getdata())
    ring_median = ring_px[len(ring_px) // 2] if ring_px else 0
    ok = peak >= 70 and peak >= ring_median + 25
    return {"peak": int(peak), "ring_median": int(ring_median), "pass": bool(ok)}


def timelapse_names(shots: dict) -> list[str]:
    """Timelapse frame names in recording order, from metadata only."""
    return sorted(n for n in shots if n.startswith("tl_"))


def make_gif(renders: Path, shots: dict, temp_root: Path | None = None) -> Path | None:
    # Frames come exclusively from valid metadata records (verified
    # paths), never from globbing timelapse/*.png — orphan frames of
    # an older run must not enter the animation (review 3).
    frames = [p for p in (metadata_shot_path(renders, shots, n)
                          for n in timelapse_names(shots)) if p is not None]
    if len(frames) < 2:
        return None
    resized = [Image.open(f).convert("RGB").resize((960, 540), Image.LANCZOS)
               for f in frames]
    out = renders / "timelapse_evening_to_night.gif"
    root = temp_root if temp_root is not None else _temp_root_path()
    out = _assert_safe_write_target(out, root)
    resized[0].save(out, save_all=True, append_images=resized[1:],
                    duration=200, loop=0, optimize=True)
    return out


def sky_percentiles(path: Path) -> tuple[float, float, float, float]:
    """(median, p99, p99.9, max) luminance of the central upper sky band."""
    im = Image.open(path).convert("L")
    w, h = im.size
    crop = np.asarray(im.crop((w // 4, int(h * 0.02), 3 * w // 4, int(h * 0.45))),
                     dtype=np.float64)
    return (float(np.percentile(crop, 50)), float(np.percentile(crop, 99)),
            float(np.percentile(crop, 99.9)), float(crop.max()))


def lower_mean(path: Path) -> float:
    """Mean luminance of the landscape band (lower half, above the very
    bottom edge) — the 0.39.0-vs-Etapa-III ground-light parity region."""
    im = Image.open(path).convert("L")
    w, h = im.size
    crop = im.crop((0, int(h * 0.55), w, int(h * 0.98)))
    return ImageStat.Stat(crop).mean[0]


def _dilate(mask: np.ndarray, radius: int) -> np.ndarray:
    h, w = mask.shape
    padded = np.pad(mask, radius, mode="constant", constant_values=False)
    out = np.zeros_like(mask)
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            if dx * dx + dy * dy <= radius * radius:
                out |= padded[radius + dy:radius + dy + h,
                              radius + dx:radius + dx + w]
    return out


def tl23_edge_max(path: Path, entry: dict | None) -> tuple[float, int, int]:
    """Largest remaining 1px luminance jump on the tl_23 sky after
    excluding bright compact sources (stars/planets/Moon rim, dilated)
    and the projected planet discs from the metadata — the review-2
    metric (max local 1px jump outside stars/planets). The primary
    edge guarantee sits in the texture itself (strict RGB 0 past
    |b| = 48 deg, see build_milky_way.py / the manifest); this check
    guards the rendered frame against any gross step that survives
    (the >15 count in the detail line tracks residual contour grain)."""
    im = Image.open(path).convert("L")
    arr = np.asarray(im).astype(np.float64)
    h, w = arr.shape
    blurred = np.asarray(im.filter(ImageFilter.BoxBlur(3))).astype(np.float64)
    peak = arr > blurred + 40.0
    excluded = _dilate(peak, 6)
    if entry:
        for planet in entry.get("planets", []):
            if not planet.get("in_frame"):
                continue
            scaled = scaled_pixel(entry, planet)
            if scaled is None:
                continue
            px, py = int(scaled[0]), int(scaled[1])
            y0, y1 = max(py - 24, 0), min(py + 25, h)
            x0, x1 = max(px - 24, 0), min(px + 25, w)
            excluded[y0:y1, x0:x1] = True
    y0, y1 = int(h * 0.02), int(h * 0.55)
    x0, x1 = int(w * 0.03), int(w * 0.97)
    sky = arr[y0:y1, x0:x1]
    excl = excluded[y0:y1, x0:x1]
    dx = np.abs(np.diff(sky, axis=1))
    dy = np.abs(np.diff(sky, axis=0))
    dx_ok = dx[~excl[:, :-1] & ~excl[:, 1:]]
    dy_ok = dy[~excl[:-1, :] & ~excl[1:, :]]
    remaining = np.concatenate([dx_ok, dy_ok]) if dx_ok.size and dy_ok.size \
        else np.zeros(0)
    if remaining.size == 0:
        return 0.0, 0, 0
    return (float(remaining.max()), int((remaining > 35).sum()),
            int((remaining > 15).sum()))


def validated_baseline_pair(renders: Path, shots: dict, baseline_dir: Path,
                            baseline_meta: dict, baseline_shots: dict,
                            name: str) -> tuple[Path | None, Path | None, list[str]]:
    """Single source of truth for baseline pairing (review 6): verifies
    0.39.0 revision, JD <= 1 min, matching scene, strict numeric
    camera_match (<= 0.5 deg) and existing metadata-backed files. Returns
    (old_path, new_path, []) only when ALL checks pass; otherwise
    (None, None, issues) so rejected pairs never enter parity checks or HTML."""
    issues: list[str] = []
    meta_block = baseline_meta.get("meta", {}) if isinstance(baseline_meta, dict) else {}
    revision = str(meta_block.get("git_revision", "")) if isinstance(meta_block, dict) else ""
    if not revision.startswith("7f42449"):
        issues.append(f"revize baseline '{revision[:12] or 'chybí'}' != 0.39.0 (7f42449)")
    old = baseline_shots.get(name)
    new = shots.get(name)
    if not isinstance(old, dict) or not isinstance(new, dict):
        issues.append(f"{name}: chybí metadata na některé straně")
        return None, None, issues
    old_jd = _valid_jd(old.get("effective_jd"))
    new_jd = _valid_jd(new.get("effective_jd"))
    if old_jd is None or new_jd is None:
        issues.append(f"{name}: chybí platné nenulové effective_jd na některé straně")
    elif abs(old_jd - new_jd) * 1440.0 > 1.0:
        issues.append(f"{name}: JD se liší o {abs(old_jd - new_jd) * 1440.0:.1f} min")
    if not _scene_core(old.get("scene")) or _scene_core(old.get("scene")) != _scene_core(new.get("scene")):
        issues.append(f"{name}: zaznamenaná scéna nesouhlasí ('{old.get('scene', '')}' vs '{new.get('scene', '')}')")
    if not camera_match(old, new):
        issues.append(f"{name}: kamera (numerický směr/náklon) nesouhlasí ('{old.get('camera', '')}' vs '{new.get('camera', '')}')")
    pair_old, pair_new = baseline_pair_paths(
        renders, shots, baseline_dir, baseline_shots, name)
    if pair_old is None:
        issues.append(f"{name}: chybí ověřený soubor baseline z metadat")
    if pair_new is None:
        issues.append(f"{name}: chybí ověřený soubor Etapa III z metadat")
    if issues:
        return None, None, issues
    return pair_old, pair_new, []


def run_checks(renders: Path, shots: dict, annotated: dict,
               baseline_dir: Path, baseline_meta: dict,
               baseline_shots: dict) -> list[dict]:
    checks: list[dict] = []

    def add(name: str, ok: bool, detail: str) -> None:
        checks.append({"check": name, "pass": bool(ok), "detail": detail})

    # No black/empty frame among the recorded shots.
    black = []
    for name, entry in shots.items():
        path = shot_path(renders, shots, name)
        if path is None:
            continue
        mean, top = lum_stats(path)
        if mean <= 0.8 or top < 30:
            black.append(f"{name} (mean {mean:.1f}, max {top})")
    add("zadny_cerny_snimak", not black,
        "v pořádku" if not black else "; ".join(black))

    def mean_of(name: str) -> float | None:
        path = shot_path(renders, shots, name)
        return sky_mean(path) if path else None

    new_m, full_m = mean_of("mw_summer_new"), mean_of("mw_summer_full")
    if new_m is not None and full_m is not None:
        add("mlecna_draha_nov_vs_uplnek", new_m > full_m,
            f"nov {new_m:.2f} vs úplněk {full_m:.2f} (horní pás oblohy)")
    styles = [mean_of(n) for n in MW_STYLE_ORDER]
    if all(s is not None for s in styles):
        add("varianty_a_b_c", styles[0] < styles[1] < styles[2],
            "A %.2f < B %.2f < C %.2f" % tuple(styles))
    # Weather attenuation of the star/band SIGNAL above the sky
    # background (99th percentile minus median of the sky band): fog
    # and precipitation keep a lit sky background but erase the bright
    # structures, so the plain band mean no longer separates them from
    # a calm clear night whose band is deliberately faint.
    def sky_signal(name: str) -> float | None:
        path = shot_path(renders, shots, name)
        if path is None:
            return None
        p50, p99, _p999, _pmax = sky_percentiles(path)
        return p99 - p50

    clear_s = sky_signal("atmosphere_summer_mw")
    for wname in ("atmosphere_fog", "atmosphere_rain", "atmosphere_snow"):
        ws = sky_signal(wname)
        if ws is not None and clear_s is not None:
            add(f"utlum_{wname.removeprefix('atmosphere_')}", ws < 0.6 * clear_s,
                f"{wname} signál {ws:.1f} vs jasná noc {clear_s:.1f} (p99-median pásu oblohy)")
    shader_m, std_m = mean_of("mw_summer_new"), mean_of("mw_summer_standard")
    if shader_m is not None and std_m is not None and std_m > 0:
        ratio = shader_m / std_m
        add("shader_vs_standard", 0.45 <= ratio <= 2.2,
            f"shader {shader_m:.2f} vs standard {std_m:.2f} (poměr {ratio:.2f})")
    for name, entry in shots.items():
        path = shot_path(renders, shots, name)
        if path is None or not planet_checkable(entry):
            continue
        # Daylight frame (timelapse tl_00 at Sun +0.5 deg): the planet
        # visibility ramp is still rising in the bright sky (Venus disc
        # present at the projected position, peak 122 vs sky 106), so an
        # absolute peak-contrast criterion does not apply there.
        if float(entry.get("sun_alt_deg", -90.0)) > 0.0:
            continue
        for planet in annotatable(entry):
            res = planet_bright_check(path, entry, planet)
            key = str(planet.get("body_key", "?"))
            add(f"jas_{name}_{key}", res["pass"],
                f"peak {res['peak']} vs okolí {res['ring_median']}")
    # Calm default core (review 2): variant B on mw_summer_new must sit
    # clearly above the dark sky but never burn to white.
    core_path = shot_path(renders, shots, "mw_summer_new")
    if core_path is not None:
        p50, p99, p999, pmax = sky_percentiles(core_path)
        add("jadro_b_neprepalene", p99 < 215 and p99 > p50 + 15,
            f"varianta B: medián {p50:.1f}, 99. perc. {p99:.1f} (< 215), "
            f"99,9. perc. {p999:.1f}, max {pmax:.0f}")
    # No hard Milky Way band edge on the last timelapse frame.
    tl_path = shot_path(renders, shots, "tl_23")
    if tl_path is not None:
        edge_max, edge_count, edge_count15 = tl23_edge_max(tl_path, shots.get("tl_23"))
        add("okraj_mlecne_drahy_tl23", edge_max <= 35,
            f"max. 1px skok na obloze mimo hvězdy/planety {edge_max:.1f} "
            f"(/255, práh 35; skoků > 35: {edge_count}, > 15: {edge_count15})")
    # Baseline 0.39.0 metadata & parity (reviews 2-6): both checks and HTML
    # consume validated_baseline_pair so rejected pairs (missing numeric
    # camera, wrong JD/scene/revision) never enter brightness parity or HTML.
    problems: list[str] = []
    verified_pairs: dict[str, tuple[Path, Path]] = {}
    for name in BASELINE_ORDER:
        old_path, new_path, pair_issues = validated_baseline_pair(
            renders, shots, baseline_dir, baseline_meta, baseline_shots, name)
        if pair_issues:
            for item in pair_issues:
                if item not in problems:
                    problems.append(item)
        elif old_path is not None and new_path is not None:
            verified_pairs[name] = (old_path, new_path)
    add("baseline039_metadata", not problems,
        "JD, scéna, numerická kamera i revize 7f42449 souhlasí pro všechny páry"
        if not problems else "; ".join(problems))
    for name in BASELINE_ORDER:
        verified = verified_pairs.get(name)
        if verified is None:
            continue
        old_path, new_path = verified
        new_m = lower_mean(new_path)
        old_m = lower_mean(old_path)
        ratio = new_m / old_m if old_m > 0 else 0.0
        add(f"krajina_parita_{name}", 0.82 <= ratio <= 1.22,
            f"{name}: Etapa III {new_m:.2f} vs 0.39.0 {old_m:.2f} (poměr {ratio:.2f}, pás krajiny)")
    return checks


def renderer_label(entry: dict | None) -> str:
    """Left/right pair label derived from the recorded renderer
    field of that shot's metadata — never hardcoded (review 3)."""
    kind = str((entry or {}).get("renderer", "") or "").strip().lower()
    return {"shader": "Shader", "standard": "Standard",
            "off": "Vypnutý renderer"}.get(kind, kind or "neznámý renderer")


def meta_line(entry: dict) -> str:
    bits = []
    if entry.get("local_time"):
        off = int(entry.get("utc_offset_minutes", 60))
        sign = "+" if off >= 0 else "−"
        bits.append(f'{entry["local_time"]} UTC{sign}{abs(off) // 60}')
    bits.append("49° s. š., 16° v. d.")
    if entry.get("camera"):
        bits.append(str(entry["camera"]))
    var = entry.get("milky_way_variant") or entry.get("milky_way_style") or ""
    extra = []
    if entry.get("season"):
        extra.append(f'sezóna {entry["season"]}')
    if entry.get("weather") and entry["weather"] != "clear":
        extra.append(f'počasí {entry["weather"]}')
    if var:
        extra.append(f"varianta Mléčné dráhy {var}")
    if entry.get("renderer") and entry["renderer"] != "n/a":
        extra.append(f'renderer {entry["renderer"]}')
    return " · ".join(bits + extra)


def planet_table(entry: dict) -> str:
    rows = []
    for planet in entry.get("planets", []):
        if not (planet.get("in_frame") or planet.get("visible_estimate")):
            continue
        key = str(planet.get("body_key", ""))
        side = "V" if planet.get("elongation_east") else "Z"
        rows.append(
            "<tr><td>%s</td><td>%+.1f</td><td>%.0f°</td><td>%.0f°</td>"
            "<td>%.0f° (%s)</td><td>%s</td></tr>" % (
                html.escape(PLANET_NAMES.get(key, key)),
                float(planet.get("vmag", 0.0)).__round__(1),
                float(planet.get("alt_deg", 0.0)),
                float(planet.get("az_deg", 0.0)),
                float(planet.get("elongation_deg", 0.0)), side,
                "v záběru" if planet.get("in_frame") else "mimo záběr"))
    if not rows:
        return ""
    return ("<table><tr><th>Planeta</th><th>mag</th><th>výška</th>"
            "<th>azimut</th><th>elongace</th><th></th></tr>"
            + "".join(rows) + "</table>")


def figure(renders: Path, path: Path, entry: dict | None, fallback_label: str) -> str:
    if not path.is_file():
        return f'<div class="missing">{html.escape(fallback_label)}<br>chybí snímek</div>'
    rel = display_rel(renders, path)
    label = str((entry or {}).get("label") or fallback_label)
    caption = html.escape(label)
    if entry:
        caption += "<br>" + html.escape(meta_line(entry))
        caption += planet_table(entry)
    return (f'<figure><a href="{html.escape(str(rel))}">'
            f'<img loading="lazy" src="{html.escape(str(rel))}" '
            f'alt="{html.escape(label)}"></a>'
            f"<figcaption>{caption}</figcaption></figure>")


def pair(renders: Path, left: Path | None, right: Path | None,
         entry: dict | None, label: str,
         left_tag: str = "0.39.0 (main)", right_tag: str = "Etapa III",
         copy_left: bool = False, source_root: Path | None = None,
         temp_root: Path | None = None) -> str:
    def cell(path: Path | None, tag: str, copy_external: bool = False) -> str:
        # Displayed files come only from verified metadata records
        # and must still exist (review 4) — never a guessed filename.
        if path is None or not path.is_file():
            return f'<div class="missing">{tag}<br>chybí snímek</div>'
        rel = display_rel(renders, path,
                          copy_to=(renders / "baseline039") if copy_external else None,
                          source_root=(source_root if copy_external else None),
                          temp_root=temp_root)
        return (f'<figure><a href="{html.escape(str(rel))}">'
                f'<img loading="lazy" src="{html.escape(str(rel))}" '
                f'alt="{html.escape(tag)}"></a>'
                f"<figcaption>{html.escape(tag)}</figcaption></figure>")

    caption = html.escape(label)
    if entry:
        caption += "<br>" + html.escape(meta_line(entry)) + planet_table(entry)
    return (f'<div class="pair">{cell(left, left_tag, copy_left)} '
            f'{cell(right, right_tag)}</div>'
            f'<p class="paircap">{caption}</p>')


def write_gallery(renders: Path, shots: dict, annotated: dict,
                  gif: Path | None, checks: list[dict],
                  baseline_dir: Path, baseline_meta: dict,
                  baseline_shots: dict,
                  temp_root: Path | None = None) -> Path:
    parts = [
        "<!DOCTYPE html><html lang=\"cs\"><head><meta charset=\"utf-8\">",
        "<title>Astronomical Sky III — vizuální výstupy</title><style>",
        "body{font-family:Arial,sans-serif;background:#14161c;color:#e8e8ee;margin:24px;max-width:1520px}",
        "h1,h2{color:#fff} code{color:#9db4d8} a{color:#9db4d8}",
        ".grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(340px,1fr));gap:14px}",
        ".pair{display:grid;grid-template-columns:1fr 1fr;gap:14px}",
        ".paircap{margin:2px 0 18px;color:#cfd2dd;font-size:13px}",
        "figure{margin:0} figure img{width:100%;height:auto;display:block;border-radius:6px}",
        "figcaption{font-size:13px;padding:6px 2px;color:#cfd2dd}",
        "table{border-collapse:collapse;margin:8px 0;font-size:13px}",
        "td,th{border:1px solid #3a3f4d;padding:4px 10px;text-align:left}",
        ".missing{border:1px dashed #5a6070;border-radius:6px;padding:40px 12px;text-align:center;color:#9aa0b0}",
        ".ok{color:#8fd18f} .fail{color:#ff9d8a}",
        "img.strip{width:150px;height:auto;border-radius:4px;margin:2px}",
        ".strip-row{display:flex;flex-wrap:wrap}",
        "</style></head><body>",
        "<h1>Astronomical Sky III — Mléčná dráha, planety a viditelnost</h1>",
        "<p>Jedna hustě zastavěná vesnice (kolej s vlakem a stanicí, domy "
        "s lampami, silnice s auty, jezírko s loďkou a molem), 1600×900, "
        "lokalita 49° s. š., 16° v. d. Snímky pořídil "
        "<code>tools/asky3_capture.gd</code>; polohy planet a pásu počítá "
        "herní model (<code>scripts/astronomy/</code>). Popisky u planetárních "
        "snímků kreslí <code>tools/asky3_gallery.py</code> z pixelových "
        "souřadnic v <code>metadata.json</code>.</p>",
        "<pre>godot --path . --resolution 1600x900 "
        "--script res://tools/asky3_capture.gd -- "
        "--output=%TEMP%\\vlacky-asky3-renders\n"
        "python tools/asky3_gallery.py</pre>",
    ]

    def grid(names: list[str]) -> str:
        cells = []
        for name in names:
            path = shot_path(renders, shots, name)
            if path is not None:
                cells.append(figure(renders, path, shots.get(name), name))
        return '<div class="grid">' + "".join(cells) + "</div>" if cells else ""

    parts.append("<h2>Mléčná dráha — roční období (stejná kamera)</h2>")
    parts.append(grid([n for n, _ in MW_ORDER]))
    parts.append("<h3>Stylizace A / B / C (letní nov, stejná kamera)</h3>")
    parts.append(grid(MW_STYLE_ORDER))
    left_entry = shots.get("mw_summer_new")
    right_entry = shots.get("mw_summer_standard")
    left_tag = renderer_label(left_entry)
    right_tag = renderer_label(right_entry)
    parts.append(f"<h3>{html.escape(left_tag)} vs. bez shaderu ({html.escape(right_tag)})</h3>")
    parts.append(pair(renders, shot_path(renders, shots, "mw_summer_new"),
                      shot_path(renders, shots, "mw_summer_standard"),
                      left_entry,
                      f"{left_tag} (vlevo) vs. {right_tag} (vpravo) — stejný okamžik a kamera",
                      left_tag=left_tag, right_tag=right_tag, temp_root=temp_root))
    parts.append("<h2>Planety — čistý vs. diagnostický snímek</h2>")
    for name in PLANET_ORDER:
        path = shot_path(renders, shots, name)
        entry = shots.get(name)
        if path is None:
            continue
        ann = annotated.get(name)
        right = (figure(renders, ann, entry, name + " (popisky)") if ann
                 else '<div class="missing">bez popisků</div>')
        parts.append(f'<div class="pair">{figure(renders, path, entry, name)}{right}</div>')
    std_j = shot_path(renders, shots, "planets_jupiter_standard")
    if std_j is not None:
        parts.append("<h3>Jupiter bez shaderu (standard)</h3>")
        parts.append(grid(["planets_jupiter_standard"]))
    parts.append("<h2>Herní atmosféra v noci</h2>")
    parts.append(grid(ATMOSPHERE_ORDER))
    parts.append("<h2>Srovnání 0.39.0 vs. Etapa III (stejný svět a kamera)</h2>")
    for name in BASELINE_ORDER:
        entry = shots.get(name)
        # Only pairs that passed full metadata + numeric camera validation
        # are displayed under "stejný svět a kamera" (review 6).
        old, right, pair_issues = validated_baseline_pair(
            renders, shots, baseline_dir, baseline_meta, baseline_shots, name)
        if pair_issues:
            parts.append(
                f'<div class="missing">{html.escape(name)}: neověřený pár baseline '
                f'({html.escape("; ".join(pair_issues))})</div>')
            continue
        parts.append(pair(renders, old, right,
                          entry, name, copy_left=True,
                          source_root=baseline_dir, temp_root=temp_root))
    parts.append("<h2>Zrychlený přechod večer → noc (13. 7. 2026)</h2>")
    if gif is not None and gif.exists():
        parts.append(f'<p><img src="{html.escape(gif.name)}" '
                     f'alt="Timelapse večer do noci" style="max-width:960px;width:100%"></p>')
    else:
        parts.append("<p>Animace nevznikla (chybí snímky timelapse/).</p>")
    # Strip from valid metadata records only (review 3) — no globbing
    # of timelapse/*.png, which would resurface orphan frames.
    tl_thumbs = []
    for name in timelapse_names(shots)[::4]:
        path = metadata_shot_path(renders, shots, name)
        if path is None:
            continue
        rel = display_rel(renders, path)
        tl_thumbs.append(
            f'<a href="{html.escape(rel)}"><img loading="lazy" class="strip" '
            f'src="{html.escape(rel)}" alt="{html.escape(name)}"></a>')
    if tl_thumbs:
        parts.append(f'<div class="strip-row">{"".join(tl_thumbs)}</div>')
    parts.append("<h2>Pixelové kontroly</h2><table><tr><th>Kontrola</th>"
                 "<th>Výsledek</th><th>Podrobnost</th></tr>")
    for check in checks:
        cls = "ok" if check["pass"] else "fail"
        verdict = "PASS" if check["pass"] else "FAIL"
        parts.append(f'<tr><td>{html.escape(check["check"])}</td>'
                     f'<td class="{cls}">{verdict}</td>'
                     f'<td>{html.escape(check["detail"])}</td></tr>')
    parts.append("</table>")
    parts.append("</body></html>")
    root = temp_root if temp_root is not None else _temp_root_path()
    out = _assert_safe_write_target(renders / "gallery.html", root)
    out.write_text("\n".join(parts), encoding="utf-8")
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    temp_raw = _temp_root_raw()
    default_renders = (str(Path(temp_raw) / "vlacky-asky3-renders") if temp_raw.strip()
                       else "vlacky-asky3-renders")
    ap.add_argument("--renders", default=default_renders)
    ap.add_argument("--baseline", default=None,
                    help="folder with 0.39.0 shots (default: <renders>/baseline039)")
    args = ap.parse_args()
    renders = Path(args.renders)
    baseline_dir = Path(args.baseline) if args.baseline else renders / "baseline039"
    refusal = validate_output_paths(renders, Path(args.baseline) if args.baseline else None)
    if refusal:
        print(refusal, file=sys.stderr)
        return 2
    baseline_meta = load_json(baseline_dir / "metadata.json")
    baseline_shots = dict_shots(baseline_meta.get("shots", {})
                                if isinstance(baseline_meta, dict) else {})
    meta = load_json(renders / "metadata.json")
    shots: dict = dict_shots(meta.get("shots", {}) if isinstance(meta, dict) else {})
    if not shots:
        print(f"no shots in {renders / 'metadata.json'}", file=sys.stderr)
        return 2
    temp_root = _temp_root_path()
    annotated: dict[str, Path] = {}
    try:
        for name, entry in shots.items():
            # Only verified metadata paths are ever displayed/written
            # (shot_path checks the record and file existence).
            path = shot_path(renders, shots, name)
            if path is None:
                continue
            raw_rel = Path(str(entry.get("file", "")))
            raw_ann = renders / raw_rel.with_name(raw_rel.stem + "_annotated.png")
            ann = annotate(path, entry, temp_root=temp_root, out_path=raw_ann)
            if ann is not None:
                annotated[name] = ann
        gif = make_gif(renders, shots, temp_root=temp_root)
        checks = run_checks(renders, shots, annotated, baseline_dir,
                             baseline_meta, baseline_shots)
        checks_out = _assert_safe_write_target(renders / "checks.json", temp_root)
        checks_out.write_text(
            json.dumps({"checks": checks}, ensure_ascii=False, indent=1), encoding="utf-8")
        gallery = write_gallery(renders, shots, annotated, gif, checks,
                                baseline_dir, baseline_meta, baseline_shots,
                                temp_root=temp_root)
    except ValueError as exc:
        print(str(exc), file=sys.stderr)
        return 2
    failed = [c for c in checks if not c["pass"]]
    for check in checks:
        print(f'{"PASS" if check["pass"] else "FAIL"} {check["check"]}: {check["detail"]}')
    print(f"gallery: {gallery}")
    print(f"gif: {gif if gif else 'none'}")
    print(f"checks: {len(checks) - len(failed)}/{len(checks)} PASS")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
