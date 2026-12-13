#!/usr/bin/env python3
"""Final-set images for the Astronomical Sky II review: copies the raw
capture PNGs into a fresh <out>/images-<run-stamp> folder created by
this run, builds the Sun-path composites (per-pixel
lighter blend of the hourly fixed-camera frames), contact sheets with
Czech labels (<out>/sheets/*.png) and <out>/index.html with previews and
the solstice day-length table parsed from the SunMoon probe log.

Usage:
  python tools/asky2_final_images.py --raw <raw-dir> --out <final-dir>
      [--modes-ii <dir>] [--old038 <dir>] [--probe-log <file>]
      [--video <mp4>] [--gif <gif>] [--require-newer-than <unix-seconds>]
      [--expected-list <file>] [--verify-only]
Raw captures come from tools/asky2_final_capture.gd; --modes-ii is
tools/astronomical_sky_capture.gd --only=modes in this branch and
--old038 the same tool run unmodified at a514c18 (0.38.0).

--expected-list names the EXACT inputs of this run, one
`<kind>:<name>` per line (kind = raw|modes|old038; names are source
file names, modes/old038 names are the mode_*.png pair frames). Only
those inputs are required, so a partial run (-OnlyGroup / -SkipOld
in the .ps1 runner) verifies the groups it actually shot instead of
demanding the whole set. Verification is source-based (existence +
optional freshness in the source folders) and never consults a
previous run's images/ copies, which could mask missing inputs.
--verify-only stops after that verification: the runner builds the
video and only then runs the full build, so neither the video nor
index.html is ever produced from unverified inputs. Without an
expected list a manual run falls back to requiring every GROUPS
input (plus any extra raw g*.png frames such as the G5 sequence).
"""
import argparse
import html
import re
import shutil
import sys
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

THUMB_W, THUMB_H, LABEL_H, GAP = 640, 360, 38, 10
FONT_PATHS = [r"C:\Windows\Fonts\arial.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]

# (file, Czech label) per group, in sheet/index order.
GROUPS = {
    "g1": ("Měsíční fáze a styly Měsíce (3D, kabina míří na Měsíc)", [
        ("g1_moon_new.png", "Nov — 19. 3. 2026 18:20, Měsíc 5° nad obzorem"),
        ("g1_moon_wax_crescent.png", "Dorůstající srpek — 21. 1. 2026 18:00 (k=0,082)"),
        ("g1_moon_first_quarter.png", "První čtvrť — 25. 3. 2026 18:30 (k=0,492)"),
        ("g1_moon_full.png", "Úplněk — 1. 2. 2026 19:15 (k=1,0)"),
        ("g1_moon_last_quarter.png", "Poslední čtvrť — 11. 3. 2026 06:00 (k=0,519)"),
        ("g1_moon_wane_crescent.png", "Ubývající srpek — 14. 5. 2026 04:45 (k=0,104)"),
        ("g1_full_style_a.png", "Úplněk styl A — realistický"),
        ("g1_full_style_b.png", "Úplněk styl B — výchozí"),
        ("g1_full_style_c.png", "Úplněk styl C — výrazný"),
        ("g1_wax_crescent_style_a.png", "Srpek styl A"),
        ("g1_wax_crescent_style_b.png", "Srpek styl B — výchozí"),
        ("g1_wax_crescent_style_c.png", "Srpek styl C"),
    ]),
    "g2": ("Denní fáze Ráno / Den / Večer / Noc — 3D přehled a 2D mapa", [
        ("g2_phase_morning_3d.png", "Ráno 3D"),
        ("g2_phase_day_3d.png", "Den 3D"),
        ("g2_phase_evening_3d.png", "Večer 3D"),
        ("g2_phase_night_3d.png", "Noc 3D"),
        ("g2_phase_morning_2d.png", "Ráno 2D"),
        ("g2_phase_day_2d.png", "Den 2D"),
        ("g2_phase_evening_2d.png", "Večer 2D"),
        ("g2_phase_night_2d.png", "Noc 2D"),
    ]),
    "g3": ("Noční osvětlení, počasí, zima a srovnání 0.38.0 vs Etapa II", [
        ("g3_night_new_3d.png", "Noc nov 3D — 17. 2. 2026 22:00"),
        ("g3_night_full_3d.png", "Noc úplněk 3D — 1. 2. 2026 19:15"),
        ("g3_night_new_2d.png", "Noc nov 2D"),
        ("g3_night_full_2d.png", "Noc úplněk 2D"),
        ("g3_cab_village_full.png", "Kabina v husté vesnici — úplněk"),
        ("g3_cab_village_new.png", "Kabina v husté vesnici — nov"),
        ("g3_lake_glint_full.png", "Jezírko: odlesk úplňku, loďka a molo"),
        ("g3_lake_frozen.png", "Zamrzlé jezírko v zimě"),
        ("g3_winter_night_3d.png", "Zimní noc se sněhem 3D"),
        ("g3_winter_night_2d.png", "Zimní noc se sněhem 2D"),
        ("g3_night_fog_3d.png", "Noční mlha 3D"),
        ("g3_night_rain_3d.png", "Noční déšť 3D"),
        ("g3_night_snow_3d.png", "Noční sněžení 3D"),
        ("g3_night_fog_2d.png", "Noční mlha 2D"),
        ("g3_night_rain_2d.png", "Noční déšť 2D"),
        ("g3_night_snow_2d.png", "Noční sněžení 2D"),
        ("g3_shader_night_3d.png", "Noc úplněk 3D — shader"),
        ("g3_fallback_night_3d.png", "Noc úplněk 3D — bez shaderu (standard)"),
        ("g3_fallback_moon_full.png", "Úplněk z kabiny bez shaderu"),
        ("g3_legacy038_day_3d.png", "0.38.0 Den 3D (a514c18, původní capture)"),
        ("g3_ii_day_3d.png", "Etapa II Den 3D — stejná kamera"),
        ("g3_legacy038_night_3d.png", "0.38.0 Noc 3D (a514c18)"),
        ("g3_ii_night_3d.png", "Etapa II Noc 3D — stejná kamera"),
        ("g3_legacy038_night_2d.png", "0.38.0 Noc 2D (a514c18)"),
        ("g3_ii_night_2d.png", "Etapa II Noc 2D — stejná kamera"),
    ]),
    "g4": ("Roční období: slunovraty a dráha Slunce (49° s. š., 16° v. d.)", [
        ("g4_summer_noon.png", "Letní slunovrat, poledne — Slunce 64,4°"),
        ("g4_summer_sunset.png", "Letní slunovrat, západ z přehledu — azimut 308°"),
        ("g4_winter_noon.png", "Zimní slunovrat, poledne — Slunce 17,6°"),
        ("g4_winter_sunset.png", "Zimní slunovrat, západ — azimut 234°"),
        ("g4_path_summer_composite.png", "Dráha Slunce — léto (kompozit z hodinových snímků)"),
        ("g4_path_winter_composite.png", "Dráha Slunce — zima (kompozit z hodinových snímků)"),
        ("g4_arc_chart.png", "Graf oblouku Slunce z modelu (výška během dne)"),
    ]),
}

NOTES = [
    "Srpek Měsíce (k = 0,082) je i ve stylu C v 1600×900 jen několik pixelů široký; ve stylu B je to tenká jasná linka u okraje tmavého kotouče.",
    "Nov 19. 3. 2026 těsně po západu Slunce má k = 0,005 — kotouč je prakticky neviditelný, což odpovídá modelu.",
    "V 3D přehledech je na horizontu patrný ostrý tmavý vodorovný pás (přechod desky světa do prstence horizontu) — šev horizontu.",
    "Okna domů v kabině při úplňku svítí jako velké ploché žluté obdélníky.",
    "V 3D přehledu (pohled od jihu) jsou vidět převážně zadní stěny domů; teplá okna jsou z tohoto úhlu málo viditelná.",
    "Loďka v zimních snímcích stojí na zamrzlém jezírku.",
    "Koleje v nočním přehledu 3D nejsou v dálce dobře čitelné (tmavý pás za domy).",
    "Slunce v poledním modrém nebi je jen bledý malý kotouč; v kompozitu dráhy Slunce je zřetelné hlavně u obzoru (ráno/večer), polední část oblouku je nad horním okrajem přehledu.",
    "Letní západový kotouč je u obzoru jen malý slívek v záři obzoru; z kabiny je přesně za střechou statku, proto je záběr z přehledu.",
]

PROD_NOTES = [
    "Past produkčního API odhalená nástrojem: Main._begin_feature se pro nástroj STATION/SMALL_STATION zhroutí s chybou „Out of bounds get index“ (scripts/main.gd:4770, lookup Toolbar.FEATURE_ACTIONS). Stanice mají vlastní _begin_station_placement; herní UI tuto větev nepoužívá, jde tedy o past pro programové volající, ne o chybu v UI. Nástroj nyní stanici umisťuje přes správnou cestu.",
    "Umístění mola (scripts/pier.gd place_near/access) vyžaduje berth v bezpečné vodě — části navigace jsou od břehu odsazené o poloměr trupu 43,5. Na krátké ose malého jezírka proto molo legálně nevznikne; nástroj používá dlouhý břeh většího jezírka. Nejde o chybu, jen o pravidlo, které capture musel respektovat.",
]


def get_font(size: int) -> ImageFont.ImageFont:
    for path in FONT_PATHS:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


# Images built by this script itself from verified inputs; they are
# never required as inputs.
GENERATED_NAMES = {"g4_path_summer_composite.png", "g4_path_winter_composite.png", "g4_arc_chart.png"}


def dest_for(kind: str, name: str) -> str:
    """Image name under images/ for one expected source input."""
    if kind == "modes":
        return "g3_ii_" + name.removeprefix("mode_")
    if kind == "old038":
        return "g3_legacy038_" + name.removeprefix("mode_")
    return name


def source_for(kind: str, name: str, raw: Path, modes_ii: Path | None,
               old038: Path | None) -> Path | None:
    folder = {"raw": raw, "modes": modes_ii, "old038": old038}[kind]
    return None if folder is None else folder / name


def load_expected_list(path: str | None) -> list[tuple[str, str]] | None:
    if path is None:
        return None
    list_path = Path(path)
    if not list_path.exists():
        raise SystemExit(f"expected-inputs list not found: {list_path}")
    out = []
    # utf-8-sig: the PowerShell runner writes the list with a BOM.
    for line in list_path.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        kind, sep, name = line.partition(":")
        if not sep or kind not in ("raw", "modes", "old038") or not name:
            raise SystemExit(f"bad expected-inputs line {line!r} (want raw|modes|old038:<name>)")
        out.append((kind, name))
    return out


def expected_inputs(raw: Path, modes_ii: Path | None, old038: Path | None,
                    expected: list[tuple[str, str]] | None) -> list[tuple[str, str]]:
    """The exact inputs this run must provide. With no list (manual
    runs) fall back to every GROUPS input plus any extra raw frames
    (the G5 sequence), mapped back to their source folders."""
    if expected is not None:
        return expected
    out: list[tuple[str, str]] = []
    seen: set[tuple[str, str]] = set()

    def add(kind: str, name: str) -> None:
        if (kind, name) not in seen:
            seen.add((kind, name))
            out.append((kind, name))

    for entries in GROUPS.values():
        for name, _ in entries[1]:
            if name in GENERATED_NAMES:
                continue
            if name.startswith("g3_ii_"):
                add("modes", "mode_" + name.removeprefix("g3_ii_"))
            elif name.startswith("g3_legacy038_"):
                add("old038", "mode_" + name.removeprefix("g3_legacy038_"))
            else:
                add("raw", name)
    for src in sorted(raw.glob("g*.png")):
        if not src.name.startswith("_"):
            add("raw", src.name)
    return out


def verify_inputs(raw: Path, modes_ii: Path | None, old038: Path | None,
                  inputs: list[tuple[str, str]],
                  require_newer_than: float | None) -> tuple[list[str], list[str]]:
    """Source-based verification of the exact inputs, returning
    (missing, stale) destination names. images/ is never consulted:
    a previous run's copies there must not mask a missing or stale
    source (review fix3 P2). A file older than the run start is a
    leftover from an earlier run and counts as stale."""
    missing = []
    stale = []
    for kind, name in inputs:
        src = source_for(kind, name, raw, modes_ii, old038)
        if src is None or not src.exists():
            missing.append(dest_for(kind, name))
        elif require_newer_than is not None and src.stat().st_mtime < require_newer_than:
            stale.append(dest_for(kind, name))
    return missing, stale


def copy_inputs(raw: Path, modes_ii: Path | None, old038: Path | None, images: Path,
                inputs: list[tuple[str, str]]) -> None:
    """Copy exactly the verified inputs into images/. Runs only after
    verify_inputs passed, so every source exists. The gallery folder
    is created fresh by this run (main refuses an existing one), so
    nothing here is ever deleted and a partial run (-OnlyGroup /
    -SkipOld) in a reused output folder cannot publish a previous
    run's files through the gallery globbing, sheets or strips."""
    images.mkdir(parents=True, exist_ok=True)
    for kind, name in inputs:
        src = source_for(kind, name, raw, modes_ii, old038)
        dst = images / dest_for(kind, name)
        if src is not None and src.exists():
            shutil.copy2(src, dst)
        elif dst.exists():
            dst.unlink()


def active_groups(inputs: list[tuple[str, str]]) -> set[str]:
    """GROUPS keys that have at least one expected input (a partial
    run builds sheets/index sections only for those groups)."""
    dests = {dest_for(kind, name) for kind, name in inputs}
    return {group for group, (_, entries) in GROUPS.items()
            if any(name in dests for name, _ in entries)}


def composite_paths(images: Path) -> list[str]:
    """Sun-path composite: the noon frame as base, with every brighter
    sky pixel of the other hourly frames (Sun discs) painted over it,
    so the arc of discs stays visible instead of washing out under a
    plain lighter blend."""
    import numpy as np

    made = []
    noon_hour = {"summer": "13", "winter": "12"}
    for season in ("summer", "winter"):
        frames = sorted(images.glob(f"g4_path_{season}_[0-9][0-9].png"))
        if not frames:
            continue
        base_path = images / f"g4_path_{season}_{noon_hour[season]}.png"
        base_img = Image.open(base_path if base_path.exists() else frames[0]).convert("RGB")
        base = np.asarray(base_img).astype(np.float32)
        result = base.copy()
        sky_band = base.shape[0] * 0.68
        base_lum = base.mean(axis=2)
        for frame in frames:
            f = np.asarray(Image.open(frame).convert("RGB")).astype(np.float32)
            # Brighter-only: a warmth criterion would paste whole dark
            # twilight skies over the noon base (seen in the winter arc).
            mask = (f.mean(axis=2) - base_lum) > 22.0
            mask[int(sky_band):, :] = False
            result[mask] = f[mask]
        out = images / f"g4_path_{season}_composite.png"
        Image.fromarray(np.clip(result, 0, 255).astype(np.uint8)).save(out)
        made.append(out.name)
    return made


def make_arc_chart(images: Path, log_path: Path | None) -> str | None:
    """Model Sun-arc chart (altitude vs civil hour) from the probe ARC
    lines: the photographic composites cannot show the pale daytime
    discs, so the arc itself is plotted from SunMoon directly."""
    points: dict[str, list[tuple[int, float]]] = {"summer": [], "winter": []}
    for line in log_lines(log_path):
        m = re.search(r"ARC (summer|winter) (\d{2}) salt=(-?[\d.]+)", line)
        if m:
            points[m.group(1)].append((int(m.group(2)), float(m.group(3))))
    if not points["summer"] and not points["winter"]:
        return None
    chart = Image.new("RGB", (1600, 900), (16, 18, 24))
    draw = ImageDraw.Draw(chart)
    font = get_font(22)
    small = get_font(18)
    left, top, right, bottom = 110, 90, 1540, 800
    draw.text((left, 24), "Výška Slunce nad obzorem — letní vs. zimní slunovrat 2026 (model SunMoon, 49° s. š., 16° v. d.)", fill=(240, 240, 245), font=font)
    for alt in range(0, 71, 10):
        y = bottom - (bottom - top) * alt / 70.0
        draw.line([(left, y), (right, y)], fill=(52, 58, 72), width=1)
        draw.text((30, y - 9), f"{alt}°", fill=(180, 186, 200), font=small)
    for hour in range(0, 25, 2):
        x = left + (right - left) * hour / 24.0
        draw.text((x - 8, bottom + 12), f"{hour}:00", fill=(180, 186, 200), font=small)
    draw.line([(left, bottom - (bottom - top) * 0.0), (right, bottom)], fill=(90, 96, 112), width=2)
    colors = {"summer": (255, 176, 72), "winter": (120, 190, 255)}
    labels = {"summer": "21. 6. léto (den 16,21 h, poledne 64,4°)", "winter": "21. 12. zima (den 8,23 h, poledne 17,6°)"}
    for season in ("summer", "winter"):
        pts = [(left + (right - left) * h / 24.0, bottom - (bottom - top) * max(alt, 0.0) / 70.0)
               for h, alt in sorted(points[season])]
        if len(pts) > 1:
            draw.line(pts, fill=colors[season], width=4)
        for x, y in pts:
            draw.ellipse([x - 4, y - 4, x + 4, y + 4], fill=colors[season])
        draw.text((left + 16, top + 12 + (0 if season == "summer" else 34)), labels[season], fill=colors[season], font=font)
    draw.text((left, bottom + 48), "Pod obzorem nejsou body kreslené (výška < 0° je oříznutá na obzor).", fill=(160, 166, 182), font=small)
    out = images / "g4_arc_chart.png"
    chart.save(out)
    return out.name


def make_crops(images: Path) -> list[str]:
    """Centre crops of the G4 framed Sun shots (the noon disc is a pale
    few-pixel dot in the blue sky; the crop makes it inspectable)."""
    made = []
    for name in ("g4_summer_noon", "g4_summer_sunset", "g4_winter_noon", "g4_winter_sunset"):
        src = images / f"{name}.png"
        if not src.exists():
            continue
        im = Image.open(src).convert("RGB")
        w, h = im.size
        box = ((w - 560) // 2, (h - 560) // 2, (w + 560) // 2, (h + 560) // 2)
        out = images / f"{name}_crop.png"
        im.crop(box).save(out)
        made.append(out.name)
    return made


def make_sheet(group: str, entries: list[tuple[str, str]], images: Path, sheets: Path) -> Path | None:
    present = [(n, l) for n, l in entries if (images / n).exists()]
    if not present:
        return None
    cols = 3
    rows = (len(present) + cols - 1) // cols
    width = cols * (THUMB_W + GAP) + GAP
    height = rows * (THUMB_H + LABEL_H + GAP) + GAP
    sheet = Image.new("RGB", (width, height), (24, 26, 32))
    draw = ImageDraw.Draw(sheet)
    font = get_font(19)
    for i, (name, label) in enumerate(present):
        x = GAP + (i % cols) * (THUMB_W + GAP)
        y = GAP + (i // cols) * (THUMB_H + LABEL_H + GAP)
        thumb = Image.open(images / name).convert("RGB").resize((THUMB_W, THUMB_H), Image.LANCZOS)
        sheet.paste(thumb, (x, y))
        draw.rectangle([x, y + THUMB_H, x + THUMB_W, y + THUMB_H + LABEL_H], fill=(12, 12, 16))
        draw.text((x + 8, y + THUMB_H + 8), label, fill=(235, 235, 240), font=font)
    sheets.mkdir(parents=True, exist_ok=True)
    out = sheets / f"sheet_{group}.png"
    sheet.save(out)
    return out


def log_lines(log_path: Path | None) -> list[str]:
    if log_path is None or not log_path.exists():
        return []
    raw_bytes = log_path.read_bytes()
    # PowerShell Tee-Object (5.1) writes UTF-16LE; Godot logs may be UTF-8.
    encoding = "utf-16" if raw_bytes[:2] in (b"\xff\xfe", b"\xfe\xff") or b"\x00" in raw_bytes[:2048] else "utf-8"
    return raw_bytes.decode(encoding, errors="ignore").splitlines()


def parse_day_lengths(log_path: Path | None) -> list[dict]:
    rows: dict[str, dict] = {}
    for line in log_lines(log_path):
        m = re.search(r"EVENTS (\d{4}-\d{2}-\d{2}) day_length_hours=([\d.]+) sunrise=(\S+ \S+) noon=\S+ \S+ sunset=(\S+ \S+)", line)
        if m:
            rows[m.group(1)] = {"date": m.group(1), "length": float(m.group(2)),
                                "sunrise": m.group(3), "sunset": m.group(4)}
            continue
        m = re.search(r"EVENTS (\d{4}-\d{2}-\d{2}) noon_alt=([\d.]+)", line)
        if m and m.group(1) in rows:
            rows[m.group(1)]["noon_alt"] = float(m.group(2))
        m = re.search(r"EVENTS (\d{4}-\d{2}-\d{2}) sunset_az=([\d.]+)", line)
        if m and m.group(1) in rows:
            rows[m.group(1)]["sunset_az"] = float(m.group(2))
    return [rows[k] for k in sorted(rows)]


def figure(images: Path, name: str, label: str, out: Path) -> str:
    rel_img = images.relative_to(out) / name
    return (f'<figure><a href="{html.escape(str(rel_img))}">'
            f'<img loading="lazy" src="{html.escape(str(rel_img))}" alt="{html.escape(label)}"></a>'
            f"<figcaption>{html.escape(label)}<br><code>{html.escape(name)}</code></figcaption></figure>")


def strip(images: Path, pattern: str, out: Path, every: int = 1) -> str:
    files = sorted(images.glob(pattern))[::every]
    rel = images.relative_to(out)
    figs = "".join(
        f'<a href="{rel}/{f.name}"><img loading="lazy" class="strip" src="{rel}/{f.name}" alt="{f.name}"></a>'
        for f in files)
    return f'<div class="strip-row">{figs}</div>' if figs else ""


def write_index(out: Path, images: Path, sheets: Path, rows: list[dict],
                missing: list[str], video: Path | None, gif: Path | None,
                only_groups: set[str] | None = None) -> Path:
    parts = [
        "<!DOCTYPE html><html lang=\"cs\"><head><meta charset=\"utf-8\">",
        "<title>Astronomical Sky II — finální sada snímků</title><style>",
        "body{font-family:Arial,sans-serif;background:#14161c;color:#e8e8ee;margin:24px;max-width:1500px}",
        "h1,h2{color:#fff} code{color:#9db4d8} a{color:#9db4d8}",
        ".grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(330px,1fr));gap:14px}",
        "figure{margin:0} figure img{width:100%;height:auto;display:block;border-radius:6px}",
        "figcaption{font-size:13px;padding:6px 2px;color:#cfd2dd}",
        ".sheet{width:100%;height:auto;border-radius:8px;margin:10px 0}",
        "table{border-collapse:collapse;margin:12px 0} td,th{border:1px solid #3a3f4d;padding:6px 12px}",
        "img.strip{width:150px;height:auto;border-radius:4px;margin:2px}",
        ".strip-row{display:flex;flex-wrap:wrap} pre{background:#0d0f14;padding:12px;border-radius:6px;overflow-x:auto}",
        "</style></head><body>",
        "<h1>Astronomical Sky II — finální sada vizuálních výstupů</h1>",
        "<p>Jedna hustě zastavěná vesnice (kolej s vlakem a stanicí, domy s okny, lampy, silnice s auty, "
        "jezírko s loďkou a molem) pro všechny skupiny; v každé skupině stejný svět a kamera, rozlišení 1600×900. "
        "Měsíční fáze a polohy Slunce jsou počítané modelem <code>scripts/astronomy/sun_moon.gd</code> na 49° s. š., 16° v. d.; "
        "konkrétní výšky/azimuty/osvětlení jsou v logu capture (<code>BODY</code>/<code>AUTO</code> řádky) a u jednotlivých snímků.</p>",
        "<h2>Reprodukce</h2><pre>powershell -ExecutionPolicy Bypass -File tools\\asky2_final_set.ps1\n"
        "# nebo ručně (Godot 4.7):\n"
        "godot --path . --resolution 1600x900 --script res://tools/asky2_final_capture.gd -- --output=%TEMP%\\vlacky-asky2-final\\raw\n"
        "godot --headless --path . --script res://tools/asky2_sunmoon_probe.gd</pre>",
    ]
    if rows:
        parts.append("<h2>Délka dne z modelu (49° s. š., 16° v. d., 2026)</h2><table><tr>"
                     "<th>Datum</th><th>Délka dne (h)</th><th>Východ</th><th>Západ</th>"
                     "<th>Výška Slunce v poledne (°)</th><th>Azimut západu (°)</th></tr>")
        for r in rows:
            parts.append("<tr><td>%s</td><td>%.2f</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (
                r["date"], r["length"], r.get("sunrise", "—"), r.get("sunset", "—"),
                f"{r['noon_alt']:.1f}" if "noon_alt" in r else "—",
                f"{r['sunset_az']:.0f}" if "sunset_az" in r else "—"))
        parts.append("</table>")
    for group, (title, entries) in GROUPS.items():
        if only_groups is not None and group not in only_groups:
            continue
        parts.append(f"<h2>{html.escape(title)}</h2>")
        sheet = sheets / f"sheet_{group}.png"
        if sheet.exists():
            rel = sheet.relative_to(out)
            parts.append(f'<img class="sheet" src="{rel}" alt="Kontaktní arch {html.escape(group)}">')
        parts.append('<div class="grid">')
        for name, label in entries:
            if (images / name).exists():
                parts.append(figure(images, name, label, out))
        parts.append("</div>")
        if group == "g4":
            parts.append("<h3>Letní slunovrat — hodinové snímky 04:00–21:00</h3>")
            parts.append(strip(images, "g4_path_summer_[0-9][0-9].png", out))
            parts.append("<h3>Zimní slunovrat — hodinové snímky 07:00–17:00</h3>")
            parts.append(strip(images, "g4_path_winter_[0-9][0-9].png", out))
            parts.append("<p>Detaily středu poledních/západových záběrů (Slunce je ve dne bledý kotouč):</p><div class=\"grid\">")
            for crop_name in ("g4_summer_noon_crop.png", "g4_summer_sunset_crop.png", "g4_winter_noon_crop.png", "g4_winter_sunset_crop.png"):
                if (images / crop_name).exists():
                    parts.append(figure(images, crop_name, "Detail středu záběru", out))
            parts.append("</div>")
            parts.append("<p>Kompozity dráhy Slunce vznikly přepálením jasnějších pixelů oblohy z těchto hodinových snímků přes polední snímek. "
                         "Kamera je pevná kabina na jih s náklonem 14°: krajina a nízký oblouk (celý zimní den, letní ráno/večer) jsou v záběru, "
                         "letní polední Slunce (64°) je nad horním okrajem. Přesný průběh výšky během dne je v grafu z modelu výše; "
                         "letní západ je proto focený z přehledu (z kabiny je kotouč u obzoru přesně za střechou statku).</p>")
    parts.append("<h2>Zrychlený záznam denního cyklu (volitelně)</h2>")
    if video is not None and video.exists():
        rel = video.relative_to(out)
        parts.append(f'<p><video controls width="960" src="{rel}"></video></p>')
    if gif is not None and gif.exists():
        rel = gif.relative_to(out)
        parts.append(f'<p><img src="{rel}" alt="Denní cyklus GIF" style="max-width:960px;width:100%"></p>')
    if (video is None or not video.exists()) and (gif is None or not gif.exists()):
        parts.append("<p>Video nevzniklo (ffmpeg nebo snímky skupiny G5 nejsou k dispozici).</p>")
    parts.append("<h3>Snímky sekvence každou 2. hodinu</h3>")
    parts.append(strip(images, "g5_frame_*.png", out, every=6))
    parts.append("<h2>Objektivní nedostatky viditelné na snímcích</h2><ul>")
    for note in NOTES:
        parts.append(f"<li>{html.escape(note)}</li>")
    parts.append("</ul><h2>Nálezy v produkčním kódu (neopravováno)</h2><ul>")
    for note in PROD_NOTES:
        parts.append(f"<li>{html.escape(note)}</li>")
    parts.append("</ul>")
    if missing:
        parts.append("<h2>Chybějící soubory</h2><ul>" + "".join(f"<li>{html.escape(m)}</li>" for m in missing) + "</ul>")
    parts.append("</body></html>")
    index = out / "index.html"
    index.write_text("\n".join(parts), encoding="utf-8")
    return index


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--modes-ii")
    ap.add_argument("--old038")
    ap.add_argument("--probe-log")
    ap.add_argument("--video")
    ap.add_argument("--gif")
    ap.add_argument("--require-newer-than", type=float, default=None,
                    help="unix seconds; inputs older than this count as missing")
    ap.add_argument("--expected-list",
                    help="file with one raw|modes|old038:<name> input per line; only these inputs are required")
    ap.add_argument("--verify-only", action="store_true",
                    help="verify the expected inputs and exit without copying or writing the index")
    args = ap.parse_args()
    out = Path(args.out)
    # Fresh gallery folder per run (review fix3 point 3): the run
    # creates it below and refuses to reuse or empty an existing one,
    # so files this run did not create are never deleted, followed
    # through a symlink/junction, or published as this run's gallery.
    # index.html references it by relative path like any images/ dir.
    images = out / f"images-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
    sheets = out / "sheets"
    raw = Path(args.raw)
    modes_ii = Path(args.modes_ii) if args.modes_ii else None
    old038 = Path(args.old038) if args.old038 else None
    # Verification first (review fix3 P2): the exact expected inputs
    # must exist (and be fresh when required) in their SOURCE folders
    # before anything is copied, composited, filmed or indexed. A
    # previous run's images/ copies never count here.
    inputs = expected_inputs(raw, modes_ii, old038, load_expected_list(args.expected_list))
    missing, stale = verify_inputs(raw, modes_ii, old038, inputs, args.require_newer_than)
    if stale:
        print("STALE (older than run start, treated as missing):", ", ".join(sorted(set(stale))))
    missing = sorted(set(missing + stale))
    if missing:
        print("MISSING:", ", ".join(missing))
        return 1
    print(f"verified {len(inputs)} expected inputs")
    if args.verify_only:
        return 0
    if images.exists() or images.is_symlink():
        print(f"ERROR: gallery folder {images} already exists; refusing to reuse or delete it "
              "(choose a fresh output folder, or remove it yourself)")
        return 1
    images.mkdir(parents=True)
    copy_inputs(raw, modes_ii, old038, images, inputs)
    groups = active_groups(inputs)
    made = composite_paths(images)
    crops = make_crops(images)
    print("crops:", ", ".join(crops) if crops else "none")
    arc = make_arc_chart(images, Path(args.probe_log) if args.probe_log else None)
    print("arc chart:", arc if arc else "none")
    missing = [dest_for(kind, name) for kind, name in inputs
               if not (images / dest_for(kind, name)).exists()]
    for group, (_, entries) in GROUPS.items():
        if group not in groups:
            continue
        sheet = make_sheet(group, entries, images, sheets)
        print(f"sheet {group}: {sheet.name if sheet else 'SKIP'}")
    print("composites:", ", ".join(made) if made else "none")
    rows = parse_day_lengths(Path(args.probe_log) if args.probe_log else None)
    print("day-length rows:", len(rows))
    video = Path(args.video) if args.video else None
    gif = Path(args.gif) if args.gif else None
    index = write_index(out, images, sheets, rows, missing, video, gif, groups)
    print("index:", index)
    if missing:
        print("MISSING:", ", ".join(missing))
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())


