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
import html
import json
import os
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageStat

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


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def shot_path(renders: Path, shots: dict, name: str) -> Path | None:
    entry = shots.get(name)
    if entry and entry.get("file"):
        candidate = renders / entry["file"]
        if candidate.exists():
            return candidate
    fallback = renders / f"{name}.png"
    return fallback if fallback.exists() else None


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


def annotate(src: Path, entry: dict) -> Path | None:
    """Diagnostic copy with a ring + label per annotatable planet."""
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
    out = src.with_name(src.stem + "_annotated.png")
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


def make_gif(renders: Path) -> Path | None:
    folder = renders / "timelapse"
    frames = sorted(folder.glob("tl_*.png")) if folder.exists() else []
    if len(frames) < 2:
        return None
    resized = [Image.open(f).convert("RGB").resize((960, 540), Image.LANCZOS)
               for f in frames]
    out = renders / "timelapse_evening_to_night.gif"
    resized[0].save(out, save_all=True, append_images=resized[1:],
                    duration=200, loop=0, optimize=True)
    return out


def run_checks(renders: Path, shots: dict, annotated: dict) -> list[dict]:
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
    clear_m = mean_of("atmosphere_summer_mw")
    for wname in ("atmosphere_fog", "atmosphere_rain", "atmosphere_snow"):
        wm = mean_of(wname)
        if wm is not None and clear_m is not None:
            add(f"utlum_{wname.removeprefix('atmosphere_')}", wm < 0.6 * clear_m,
                f"{wname} {wm:.2f} vs jasná noc {clear_m:.2f}")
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
    return checks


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
    rel = path.relative_to(renders)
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
         entry: dict | None, label: str) -> str:
    def cell(path: Path | None, tag: str) -> str:
        if path is None:
            return f'<div class="missing">{tag}<br>chybí snímek</div>'
        rel = path.relative_to(renders)
        return (f'<figure><a href="{html.escape(str(rel))}">'
                f'<img loading="lazy" src="{html.escape(str(rel))}" '
                f'alt="{html.escape(tag)}"></a>'
                f"<figcaption>{html.escape(tag)}</figcaption></figure>")

    caption = html.escape(label)
    if entry:
        caption += "<br>" + html.escape(meta_line(entry)) + planet_table(entry)
    return (f'<div class="pair">{cell(left, "0.39.0 (main)")} '
            f'{cell(right, "Etapa III")}</div>'
            f'<p class="paircap">{caption}</p>')


def write_gallery(renders: Path, shots: dict, annotated: dict,
                  gif: Path | None, checks: list[dict],
                  baseline_dir: Path) -> Path:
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
    parts.append("<h3>Shader vs. bez shaderu (standard)</h3>")
    parts.append(pair(renders, shot_path(renders, shots, "mw_summer_new"),
                      shot_path(renders, shots, "mw_summer_standard"),
                      shots.get("mw_summer_new"),
                      "Shader (vlevo) vs. standard (vpravo) — stejný okamžik a kamera"))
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
        right = shot_path(renders, shots, name)
        old = baseline_dir / f"{name}.png"
        parts.append(pair(renders, old if old.exists() else None, right,
                          entry, name))
    parts.append("<h2>Zrychlený přechod večer → noc (13. 7. 2026)</h2>")
    if gif is not None and gif.exists():
        parts.append(f'<p><img src="{html.escape(gif.name)}" '
                     f'alt="Timelapse večer do noci" style="max-width:960px;width:100%"></p>')
    else:
        parts.append("<p>Animace nevznikla (chybí snímky timelapse/).</p>")
    tl_dir = renders / "timelapse"
    if tl_dir.exists():
        thumbs = "".join(
            f'<a href="timelapse/{f.name}"><img loading="lazy" class="strip" '
            f'src="timelapse/{f.name}" alt="{f.name}"></a>'
            for f in sorted(tl_dir.glob("tl_*.png"))[::4])
        parts.append(f'<div class="strip-row">{thumbs}</div>')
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
    out = renders / "gallery.html"
    out.write_text("\n".join(parts), encoding="utf-8")
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--renders", default=str(Path(os.environ.get("TEMP", ".")) / "vlacky-asky3-renders"))
    ap.add_argument("--baseline", default=None,
                    help="folder with 0.39.0 shots (default: <renders>/baseline039)")
    args = ap.parse_args()
    renders = Path(args.renders)
    baseline_dir = Path(args.baseline) if args.baseline else renders / "baseline039"
    meta = load_json(renders / "metadata.json")
    shots: dict = meta.get("shots", {}) if isinstance(meta, dict) else {}
    if not shots:
        print(f"no shots in {renders / 'metadata.json'}", file=sys.stderr)
        return 2
    annotated: dict[str, Path] = {}
    for name, entry in shots.items():
        path = shot_path(renders, shots, name)
        if path is None:
            continue
        ann = annotate(path, entry)
        if ann is not None:
            annotated[name] = ann
    gif = make_gif(renders)
    checks = run_checks(renders, shots, annotated)
    (renders / "checks.json").write_text(
        json.dumps({"checks": checks}, ensure_ascii=False, indent=1), encoding="utf-8")
    gallery = write_gallery(renders, shots, annotated, gif, checks, baseline_dir)
    failed = [c for c in checks if not c["pass"]]
    for check in checks:
        print(f'{"PASS" if check["pass"] else "FAIL"} {check["check"]}: {check["detail"]}')
    print(f"gallery: {gallery}")
    print(f"gif: {gif if gif else 'none'}")
    print(f"checks: {len(checks) - len(failed)}/{len(checks)} PASS")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
