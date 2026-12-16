#!/usr/bin/env python3
"""Etapa IV gallery in one command: renders the game (Godot capture
scripts at 2000x1200, model LOD on) into %TEMP%\\vlacky-asky4-gallery\\
and builds a static, dependency-free index.html there.

  python tools/asky4_gallery.py [--section=all|constellations|seasons|
      planetarium|telescope|sequence|standard] [--skip-telescope]
      [--godot=<exe>] [--output=<folder>]

Sections: constellations (9 constellations x 5 layers + 2 group
views), seasons (4x south/north with artwork), planetarium (entry
star, observation mode, zenith, compass, selections, parents panel),
telescope (the reused tools/asky_telescope_capture.gd plus the
1.0-degree field and the standard-fallback constellation from
tools/asky4_gallery_capture.gd), sequence (8-step Leo visit).
Every shot card carries date/time, locality (lat/lon), camera
(azimuth, elevation, FOV), renderer and git revision from the
capture metadata.json files. Shots a capture could not make appear
as missing cards with the recorded reason. Renders, HTML and logs
stay under %TEMP% only; nothing is written to the repository.
"""
import argparse
import html
import json
import os
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DEFAULT_GODOT = os.path.join(os.path.expanduser("~"), "Downloads",
                             "Godot_v4.7.2-stable_win64.exe",
                             "Godot_v4.7.2-stable_win64_console.exe")

CONST_IDS = ["Leo", "Cnc", "UMa", "UMi", "Cyg", "Peg", "Dra", "CMa", "Ori"]
CONST_NAMES = {"Leo": "Lev", "Cnc": "Rak", "UMa": "Velká medvědice",
               "UMi": "Malá medvědice", "Cyg": "Labuť", "Peg": "Pegas",
               "Dra": "Drak", "CMa": "Velký pes", "Ori": "Orion"}
LAYERS = [("stars", "jen hvězdy"), ("lines", "hvězdy a spojnice"),
          ("gentle", "jemná ilustrace"),
          ("highlight", "zvýrazněná ilustrace po výběru"),
          ("named", "s názvem (Názvy objektů)")]
SEASON_IDS = [("winter", "Zima (sněhem pokrytá krajina)"), ("spring", "Jaro"),
              ("summer", "Léto"), ("autumn", "Podzim")]
PLANETARIUM_SHOTS = [
    ("entry_gold_star", "Běžný 3D pohled: zlatá hvězda vpravo (vstup)"),
    ("entry_cab", "Vstupní hvězda v kabině lokomotivy"),
    ("explore_south", "Režim pozorování: vstup a rozhlížení k jihu"),
    ("explore_zenith", "Volné rozhlížení: zenit"),
    ("compass_north", "Kompas: sever nahoře při pohledu na sever"),
    ("selection_constellation", "Výběr souhvězdí (Lev)"),
    ("selection_planet", "Výběr planety (Jupiter)"),
    ("parents_sky", "Pro rodiče → Obloha (volby Pozorování oblohy)"),
]
SEQUENCE_SHOTS = [
    ("seq_1_entry", "1. Běžný pohled, zlatá hvězda zve k obloze"),
    ("seq_2_enter", "2. Vstup do pozorování, rozhlédnutí"),
    ("seq_3_aim_leo", "3. Namířeno na Lva (jen spojnice)"),
    ("seq_4_tap_leo", "4. Ťuk na Lva: ilustrace nadechuje"),
    ("seq_5_leo_art", "5. Ilustrace Lva se objevila"),
    ("seq_6_telescope", "6. Dalekohled na Jupiter (pole 3°)"),
    ("seq_7_detail", "7. Detail Jupiteru"),
    ("seq_8_back", "8. Zpět v pozorování u Lva"),
]
# Telescope section: (shot name, gallery caption). Rendered by the
# reused tools/asky_telescope_capture.gd into telescope/, except
# telescope_zoom_1deg and standard_constellation_leo, which the
# gallery capture script adds in renders/.
TELESCOPE_SHOTS = [
    ("moon_full", "Měsíc v úplňku (skutečné pole 1,2°)"),
    ("moon_crescent", "Měsíc jako srpek (skutečné pole 1,2°)"),
    ("jupiter_real", "Jupiter: skutečný pohled s Galileovými měsíci (okulár A)"),
    ("jupiter_detail", "Jupiter: stylizovaný detail"),
    ("saturn_detail", "Saturn s prstenci (detail)"),
    ("mars_detail", "Mars (detail)"),
    ("venus_detail", "Venuše jako srpek (detail)"),
    ("pleiades_real", "Plejády (skutečné pole 3°, slabé hvězdy do mag 8)"),
    ("sun_block", "Blokace Slunce: zavřená clona okuláru"),
    ("compare_explorer", "Srovnání: běžný pohled na Jupiter"),
    ("compare_telescope", "Srovnání: dalekohled na stejné místo"),
    ("eyepiece_b", "Okulár B (kovový rámeček)"),
    ("eyepiece_c", "Okulár C (hvězdicová záměrná osa)"),
    ("seq_1_field3", "Přiblížení: pole 3°"),
    ("telescope_zoom_1deg", "Přiblížení: pole 1,0°"),
    ("seq_2_field04", "Přiblížení: pole 0,4°"),
    ("standard_jupiter_detail", "Standard fallback: Jupiter detail"),
    ("standard_saturn_detail", "Standard fallback: Saturn detail"),
    ("standard_constellation_leo", "Standard fallback: Lev s ilustrací"),
]

CSS = """
body { font-family: system-ui, sans-serif; margin: 1.2rem; background: #101623; color: #e8ecf4; }
h1 { font-size: 1.3rem; margin: 0 0 .3rem; }
h2 { font-size: 1.1rem; margin: 1.6rem 0 .6rem; border-bottom: 1px solid #33415e; padding-bottom: .25rem; }
.sub { color: #9fb0cc; font-size: .85rem; margin-bottom: 1rem; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(340px, 1fr)); gap: 1rem; }
.card { background: #1a2338; border-radius: 10px; overflow: hidden; padding-bottom: .55rem; }
.card img { width: 100%; display: block; }
.cap { font-weight: 600; margin: .5rem .7rem .15rem; font-size: .92rem; }
.meta { color: #9fb0cc; font-size: .76rem; margin: 0 .7rem; line-height: 1.45; }
.missing { border: 1px dashed #7a5a3a; background: #241d16; padding: 2.2rem .7rem; text-align: center; color: #e8c9a0; }
.missing .cap { color: #e8c9a0; }
a { color: #bcd2ff; }
code { background: #232f47; padding: .05rem .3rem; border-radius: 4px; }
"""


def temp_root() -> Path:
    raw = os.environ.get("TEMP") or os.environ.get("TMP") or ""
    if not raw.strip():
        raise SystemExit("proměnná TEMP ani TMP není nastavena; výstup patří do %TEMP%")
    return Path(os.path.realpath(raw))


def validate_output(out: Path) -> Path:
    root = temp_root()
    real = Path(os.path.realpath(str(out)))
    try:
        real.relative_to(Path(os.path.realpath(str(REPO))))
        raise SystemExit(f"výstup nesmí ležet v checkoutu projektu: {out}")
    except ValueError:
        pass
    if real != root and root not in real.parents:
        raise SystemExit(f"výstup musí ležet pod %TEMP% ({root}): {out}")
    return real


def find_godot(explicit: str | None) -> str:
    for cand in (explicit, os.environ.get("GODOT_CONSOLE"), DEFAULT_GODOT,
                 shutil.which("godot"), shutil.which("godot4")):
        if cand and Path(cand).exists():
            return cand
    raise SystemExit("Godot exe nenalezen; zadej --godot=<cesta> nebo GODOT_CONSOLE")


def run_godot(godot: str, script: str, output: Path, only: str | None,
              log_path: Path) -> int:
    args = [godot, "--path", str(REPO), "--resolution", "2000x1200",
            "--script", f"res://{script}", "--", f"--output={output}"]
    if only:
        args.append(f"--only={only}")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    print(f"[galerie] {script} --only={only or 'vše'} -> {output}", flush=True)
    with open(log_path, "w", encoding="utf-8", errors="replace") as log:
        proc = subprocess.run(args, cwd=str(REPO), stdout=log,
                              stderr=subprocess.STDOUT)
    print(f"[galerie] hotovo (exit {proc.returncode}), log: {log_path}", flush=True)
    return proc.returncode


def load_meta(folder: Path) -> dict:
    path = folder / "metadata.json"
    if not path.exists():
        return {"shots": {}, "missing": {}}
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        return {"shots": {}, "missing": {}}
    return data


def jd_to_utc(jd: float) -> str:
    try:
        dt = datetime.fromtimestamp((jd - 2440587.5) * 86400.0, tz=timezone.utc)
        return dt.strftime("%Y-%m-%d %H:%M UTC")
    except (ValueError, OverflowError, OSError):
        return f"JD {jd:.4f}"


def fmt_num(value, digits=1) -> str:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return "?"
    return ("%.*f" % (digits, float(value))).replace(".", ",")


def shot_meta_lines(entry: dict) -> list[str]:
    lines = []
    when = entry.get("local_time") or (jd_to_utc(float(entry["jd_utc"]))
                                       if isinstance(entry.get("jd_utc"), (int, float)) else "")
    if when:
        lines.append(f"📅 {when}")
    lat, lon = entry.get("latitude_deg"), entry.get("longitude_deg")
    if isinstance(lat, (int, float)) and isinstance(lon, (int, float)):
        lines.append(f"📍 {fmt_num(lat)}° s. š., {fmt_num(lon)}° v. d.")
    explorer = entry.get("explorer") or {}
    az = explorer.get("az_deg", entry.get("camera_yaw_deg"))
    el = explorer.get("el_deg", entry.get("camera_pitch_deg"))
    fov = entry.get("camera_fov_deg")
    if isinstance(az, (int, float)):
        lines.append(f"🧭 azimut {fmt_num(az, 0)}°, výška {fmt_num(el)}°, "
                     f"FOV {fmt_num(fov, 0)}°")
    extra = []
    if entry.get("season"):
        extra.append(f"období {entry['season']}")
    if entry.get("weather"):
        extra.append(f"počasí {entry['weather']}")
    if entry.get("renderer"):
        extra.append(f"renderer {entry['renderer']}")
    tel = entry.get("telescope") or {}
    if isinstance(tel, dict) and tel.get("field_deg"):
        extra.append(f"pole {fmt_num(tel['field_deg'])}°")
    if extra:
        lines.append(" · ".join(str(x) for x in extra))
    rev = str(entry.get("git_revision", ""))
    if rev:
        lines.append(f"revize {rev[:7]}")
    return lines


def make_thumb(src: Path, dest: Path) -> Path | None:
    try:
        from PIL import Image
        im = Image.open(src).convert("RGB")
        im.thumbnail((640, 640))
        dest.parent.mkdir(parents=True, exist_ok=True)
        im.save(dest, quality=85)
        return dest
    except Exception as exc:  # PIL nedostupný / vadný PNG: odkaz na plný snímek
        print(f"[galerie] náhled {src.name} přeskočen ({exc})")
        return None


def expected_sections(section: str) -> list[tuple[str, list[tuple[str, str]]]]:
    constellations = []
    for cid in CONST_IDS:
        for suffix, layer_label in LAYERS:
            constellations.append((f"{cid}_{suffix}",
                                   f"{CONST_NAMES[cid]}: {layer_label}"))
    constellations.append(("group_winter_ori_cma_tau",
                           "Skupina: Orion, Velký pes a Býk"))
    constellations.append(("group_summer_cyg_lyr_aql",
                           "Skupina: Labuť, Lyra a Orel"))
    seasons = []
    for sid, sname in SEASON_IDS:
        seasons.append((f"{sid}_south", f"{sname}: noc k jihu s ilustracemi"))
        seasons.append((f"{sid}_north", f"{sname}: noc k severu s ilustracemi"))
    all_sections = [
        ("Souhvězdí", constellations),
        ("Roční období (noc, režim pozorování)", seasons),
        ("Planetárium", PLANETARIUM_SHOTS),
        ("Dalekohled", TELESCOPE_SHOTS),
        ("Sekvence návštěvy", SEQUENCE_SHOTS),
    ]
    if section == "all":
        return all_sections
    if section == "standard":
        return [("Dalekohled (standard fallback)",
                 [s for s in TELESCOPE_SHOTS if s[0] == "standard_constellation_leo"])]
    wanted = {"constellations": "Souhvězdí", "seasons": "Roční období (noc, režim pozorování)",
              "planetarium": "Planetárium", "telescope": "Dalekohled",
              "sequence": "Sekvence návštěvy"}
    return [s for s in all_sections if s[0] == wanted.get(section, "")]


def build_html(out: Path, section: str, renders: Path, telescope_dir: Path) -> dict:
    gal_meta = load_meta(renders)
    tel_meta = load_meta(telescope_dir)
    shots = {}
    shots.update(gal_meta.get("shots") or {})
    shots.update(tel_meta.get("shots") or {})
    missing = {}
    missing.update(gal_meta.get("missing") or {})
    missing.update(tel_meta.get("missing") or {})
    roots = {"telescope_zoom_1deg": renders, "standard_constellation_leo": renders}
    counts = {}
    cards_by_title = {}
    for title, items in expected_sections(section):
        cards = []
        ok = 0
        for name, fallback_label in items:
            entry = shots.get(name)
            root = roots.get(name, telescope_dir if name in (tel_meta.get("shots") or {}) else renders)
            png = root / f"{name}.png" if entry else None
            if entry and png is not None and png.exists():
                ok += 1
                label = str(entry.get("label") or fallback_label)
                thumb = make_thumb(png, out / "thumbs" / f"{name}.jpg")
                img_rel = thumb.relative_to(out).as_posix() if thumb else png.relative_to(out).as_posix()
                href = png.relative_to(out).as_posix()
                meta = "<br>".join(html.escape(line) for line in shot_meta_lines(entry))
                cards.append(
                    f'<div class="card"><a href="{html.escape(href)}">'
                    f'<img src="{html.escape(img_rel)}" alt="{html.escape(label)}" loading="lazy"></a>'
                    f'<div class="cap">{html.escape(label)}</div>'
                    f'<div class="meta">{html.escape(name)}<br>{meta}</div></div>')
            else:
                reason = ""
                rec = missing.get(name)
                if isinstance(rec, dict) and rec.get("reason"):
                    reason = str(rec["reason"])
                elif entry:
                    reason = "soubor PNG chybí na disku"
                else:
                    reason = "snímek se nepodařilo vyrobit (viz logy)"
                cards.append(
                    f'<div class="card"><div class="missing">'
                    f'<div class="cap">Chybí: {html.escape(fallback_label)}</div>'
                    f'<div class="meta">{html.escape(name)}<br>{html.escape(reason)}</div>'
                    f'</div></div>')
        counts[title] = (ok, len(items))
        cards_by_title[title] = cards
    rev = ""
    for meta in (gal_meta, tel_meta):
        cap = meta.get("capture") or {}
        rev = str(cap.get("git_revision") or rev)
    total_ok = sum(v[0] for v in counts.values())
    total_all = sum(v[1] for v in counts.values())
    body = [f"<h2>{html.escape(t)}</h2><div class='grid'>"
            + "".join(cards_by_title[t]) + "</div>" for t, _ in expected_sections(section)]
    doc = (
        "<!DOCTYPE html>\n<html lang=\"cs\">\n<head><meta charset=\"utf-8\">"
        "<title>Vláčky — galerie Etapy IV (planetárium a dalekohled)</title>"
        f"<style>{CSS}</style></head>\n<body>"
        "<h1>Vláčky — Etapa IV: planetárium a dalekohled</h1>"
        f"<div class=\"sub\">Vygenerováno {datetime.now().strftime('%Y-%m-%d %H:%M')} · "
        f"revize <code>{html.escape(rev[:12])}</code> · snímky {total_ok}/{total_all} · "
        "rozlišení 2000×1200, LOD zapnuta · reprodukce: "
        "<code>python tools/asky4_gallery.py</code></div>"
        + "".join(body) + "</body>\n</html>\n")
    (out / "index.html").write_text(doc, encoding="utf-8")
    return counts


def main() -> int:
    parser = argparse.ArgumentParser(description="Galerie Etapy IV z renderů hry")
    parser.add_argument("--output", default=None,
                        help="výstupní složka (výchozí %%TEMP%%\\vlacky-asky4-gallery)")
    parser.add_argument("--section", default="all",
                        choices=["all", "constellations", "seasons", "planetarium",
                                 "telescope", "sequence", "standard"])
    parser.add_argument("--skip-telescope", action="store_true",
                        help="přeskočit znovu běh tools/asky_telescope_capture.gd")
    parser.add_argument("--godot", default=None)
    args = parser.parse_args()
    raw_out = Path(args.output) if args.output else temp_root() / "vlacky-asky4-gallery"
    out = validate_output(raw_out)
    renders = out / "renders"
    telescope_dir = out / "telescope"
    renders.mkdir(parents=True, exist_ok=True)
    telescope_dir.mkdir(parents=True, exist_ok=True)
    godot = find_godot(args.godot)
    logs = out / "logs"
    # Which gallery-capture groups this invocation renders.
    if args.section == "all":
        capture_only = None
        want_telescope = not args.skip_telescope
    elif args.section == "telescope":
        capture_only = "telescope1deg,standard"
        want_telescope = not args.skip_telescope
    elif args.section == "standard":
        capture_only = "standard"
        want_telescope = False
    else:
        capture_only = args.section
        want_telescope = False
    codes = [run_godot(godot, "tools/asky4_gallery_capture.gd",
                       renders, capture_only,
                       logs / "gallery_capture.log")]
    if want_telescope:
        codes.append(run_godot(godot, "tools/asky_telescope_capture.gd",
                               telescope_dir, None,
                               logs / "telescope_capture.log"))
    counts = build_html(out, args.section, renders, telescope_dir)
    print("[galerie] " + " · ".join(f"{t}: {ok}/{total}"
                                     for t, (ok, total) in counts.items()))
    print(f"[galerie] index.html: {out / 'index.html'}")
    if not (renders / "metadata.json").exists():
        print("[galerie] POZOR: chybí metadata galerijního capture (viz logy)")
        return 2
    return 0 if all(code == 0 for code in codes) else 1


if __name__ == "__main__":
    sys.exit(main())

