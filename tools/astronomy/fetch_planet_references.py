#!/usr/bin/env python3
"""Development-only reference fetcher for the planet model (Etapa III-B).

Queries the NASA JPL Horizons API (https://ssd.jpl.nasa.gov/api/horizons.api,
DE441 ephemeris, observer table at virtual SITE_COORD places) and stores the
results in tools/astronomy/planet_references.json. The game itself never
uses the network or this file at runtime; tests/planet_checks.gd reads the
stored values as independent ground truth.

What is fetched (all positions are topocentric observer values):
- For Mercury..Neptune and the Sun at a set of instants: astrometric
  RA/Dec (ICRF), apparent RA/Dec (equinox of date), azimuth/elevation,
  apparent visual magnitude, observer range and observer-centered
  ecliptic longitude/latitude (quantities 1, 2, 4, 9, 20, 31).
- Key instants are discovered here from daily Horizons vector tables
  (geocentric ecliptic longitudes): Venus greatest eastern/western
  elongations and a superior conjunction, Mercury greatest elongations
  and an inferior conjunction, Mars opposition and a retrograde window,
  Jupiter and Saturn oppositions. Fixed instants cover other months and
  years (1900/1950/2050/2100), latitudes 0 / -35 / 49 / 69.6 deg, bodies
  above and below the horizon, and Uranus/Neptune control moments.
- Derived geometry computed here from the Horizons directions only
  (elongation, elongation east/west flag, phase angle, illuminated
  fraction).

Telescope references (Etapa IV-E1, `--telescope`): a second, separate
output (tools/astronomy/telescope_references.json) for the telescope
model (jupiter_moons.gd / planet_disc.gd), read by tests/planet_checks.gd:
- Jupiter (599) and the Galilean moons Io..Callisto (501..504) observer
  rows (quantities 1, 2, 20) at eight instants, with derived tangent-plane
  offsets (dRA*cosDec, dDec in arcseconds, from the apparent places);
- Saturn (699) quantities 1, 2, 13, 14, 17, 20, 32 -- including NP.ang
  (17), the planetodetic sub-observer latitude (14) at the 2025-03-23
  ring-plane crossing, and the pole RA/Dec (32) used here to derive the
  planetocentric ring latitude B (quantity 14 itself is planetodetic,
  which for Saturn's oblateness differs from B by up to ~5 deg);
- Jupiter/Mars quantity 17 (NP.ang) and 32 (pole), and Venus/Mercury/Mars
  quantities 10 (Illu%) and 13 (Ang-diam, arcseconds).

Usage: python tools/astronomy/fetch_planet_references.py [--output <json>]
       python tools/astronomy/fetch_planet_references.py --telescope
           [--telescope-output <json>]
Requires network access to ssd.jpl.nasa.gov. Pure Python 3 stdlib.
"""

import argparse
import json
import math
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

HORIZONS_URL = "https://ssd.jpl.nasa.gov/api/horizons.api"
AU_KM = 149597870.7

PLANET_COMMANDS = {
    "mercury": "199",
    "venus": "299",
    "mars": "499",
    "jupiter": "599",
    "saturn": "699",
    "uranus": "799",
    "neptune": "899",
}
SUN_COMMAND = "10"
OBLIQUITY_DEG = 23.43928  # fixed mean obliquity, discovery only


def julian_date_utc(dt):
    """Meeus ch. 7 proleptic Gregorian JD for an aware UTC datetime."""
    y, m = dt.year, dt.month
    if m <= 2:
        y -= 1
        m += 12
    a = math.floor(y / 100)
    b = 2 - a + math.floor(a / 4)
    jd_day = math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + dt.day + b - 1524.5
    seconds = dt.hour * 3600 + dt.minute * 60 + dt.second + dt.microsecond / 1e6
    return jd_day + seconds / 86400.0


def fmt_dt(dt):
    return dt.strftime("%Y-%m-%d %H:%M")


def parse_ra(text):
    """Horizons sexagesimal RA 'HH MM SS.ss' -> degrees."""
    parts = text.strip().split()
    if len(parts) < 3:
        return None
    try:
        return (float(parts[0]) * 15.0 + float(parts[1]) * 0.25
                + float(parts[2]) * (15.0 / 3600.0)) % 360.0
    except ValueError:
        return None


def parse_dec(text):
    """Horizons sexagesimal Dec '+DD MM SS.s' -> degrees."""
    parts = text.strip().split()
    if len(parts) < 3:
        return None
    sign = -1.0 if parts[0].startswith("-") else 1.0
    try:
        return sign * (abs(float(parts[0])) + float(parts[1]) / 60.0
                       + float(parts[2]) / 3600.0)
    except ValueError:
        return None


def parse_float(text):
    text = text.strip()
    if not text or text == "n.a.":
        return None
    try:
        return float(text)
    except ValueError:
        return None


class Horizons:
    """Minimal Horizons client; records every query."""

    def __init__(self):
        self.queries = []

    def _get(self, params, what):
        url = HORIZONS_URL + "?" + urllib.parse.urlencode(params)
        self.queries.append({"url": url, "what": what})
        last_error = None
        for attempt in range(4):
            try:
                request = urllib.request.Request(
                    url, headers={"User-Agent": "vlacky-planet-references/1.0"})
                with urllib.request.urlopen(request, timeout=120) as response:
                    text = response.read().decode("ascii", errors="replace")
                time.sleep(0.2)
                return text
            except Exception as error:  # network hiccup: back off and retry
                last_error = error
                time.sleep(2.0 * (attempt + 1))
        raise RuntimeError(f"Horizons request failed ({what}): {last_error}")

    def observer(self, command, quantities, start_dt, stop_dt, step,
                 lat_deg, lon_deg, alt_m=0.0):
        params = {
            "format": "text",
            "COMMAND": f"'{command}'",
            "OBJ_DATA": "'NO'",
            "MAKE_EPHEM": "'YES'",
            "EPHEM_TYPE": "'OBSERVER'",
            "CENTER": "'coord@399'",
            "SITE_COORD": f"'{lon_deg:g},{lat_deg:g},{alt_m:g}'",
            "START_TIME": f"'{fmt_dt(start_dt)}'",
            "STOP_TIME": f"'{fmt_dt(stop_dt)}'",
            "STEP_SIZE": f"'{step}'",
            "QUANTITIES": f"'{quantities}'",
            "CSV_FORMAT": "'YES'",
        }
        return parse_observer_table(self._get(params, f"observer {command}"))

    def instant(self, command, dt, lat_deg, lon_deg):
        """One observer row at an exact UTC minute (quantities 1,2,4,9,20,31)."""
        rows = self.observer(command, "1,2,4,9,20,31", dt,
                              dt + timedelta(minutes=1), "1m",
                              lat_deg, lon_deg)
        if not rows:
            raise RuntimeError(f"no Horizons row for command {command} at {dt}")
        return rows[0]

    def vectors(self, command, start_dt, stop_dt, step_days=1):
        """Daily geocentric state vectors (AU, ICRF) for discovery sweeps."""
        params = {
            "format": "text",
            "COMMAND": f"'{command}'",
            "OBJ_DATA": "'NO'",
            "MAKE_EPHEM": "'YES'",
            "EPHEM_TYPE": "'VECTORS'",
            "CENTER": "'399'",
            "REF_PLANE": "'FRAME'",
            "REF_SYSTEM": "'ICRF'",
            "VEC_TABLE": "'2'",
            "OUT_UNITS": "'AU-D'",
            "START_TIME": f"'{fmt_dt(start_dt)}'",
            "STOP_TIME": f"'{fmt_dt(stop_dt)}'",
            "STEP_SIZE": f"'{step_days}d'",
            "CSV_FORMAT": "'YES'",
        }
        return parse_vector_table(self._get(params, f"vectors {command}"))


def parse_observer_table(text):
    """Parse a Horizons CSV observer table into dict rows keyed by header."""
    lines = text.splitlines()
    header_at = None
    for i, line in enumerate(lines):
        if "Date__(UT)" in line:
            header_at = i
            break
    if header_at is None:
        raise RuntimeError("Horizons response has no table header:\n" + text[:2000])
    names = [name.strip() for name in lines[header_at].split(",")]
    rows = []
    for line in lines[header_at + 1:]:
        if line.strip().startswith("$$EOE"):
            break
        if len(line.strip()) < 10 or not line.strip()[0].isdigit():
            continue
        fields = [field.strip() for field in line.split(",")]
        if len(fields) < len(names):
            fields += [""] * (len(names) - len(fields))
        raw = dict(zip(names, fields))
        when = datetime.strptime(fields[0].strip(), "%Y-%b-%d %H:%M")
        rows.append({
            "dt_utc": when.replace(tzinfo=timezone.utc),
            "ra_ast_deg": parse_ra(raw.get("R.A._(ICRF)", "")),
            "dec_ast_deg": parse_dec(raw.get("DEC__(ICRF)", "")),
            "ra_app_deg": parse_ra(raw.get("R.A.__(a-app)", "")),
            "dec_app_deg": parse_dec(raw.get("DEC_(a-app)", "")),
            "az_deg": parse_float(raw.get("Azi_(a-app)", "")),
            "el_deg": parse_float(raw.get("Elev_(a-app)", "")),
            "apmag": parse_float(raw.get("APmag", "")),
            "delta_au": parse_float(raw.get("delta", "")),
            "ecl_lon_deg": parse_float(raw.get("ObsEcLon", "")),
            "ecl_lat_deg": parse_float(raw.get("ObsEcLat", "")),
            "ang_diam_arcsec": parse_float(raw.get("Ang-diam", "")),
            "illu_pct": parse_float(raw.get("Illu%", "")),
            "sub_lon_deg": parse_float(raw.get("ObsSub-LON", "")),
            "sub_lat_deg": parse_float(raw.get("ObsSub-LAT", "")),
            "np_ang_deg": parse_float(raw.get("NP.ang", "")),
            "np_dist": parse_float(raw.get("NP.dist", "")),
            "pole_ra_deg": parse_float(raw.get("N.Pole-RA", "")),
            "pole_dec_deg": parse_float(raw.get("N.Pole-DC", "")),
        })
    return rows


def parse_vector_table(text):
    """Parse a Horizons CSV vector table into (jd, (x, y, z)) AU rows."""
    lines = text.splitlines()
    header_at = None
    for i, line in enumerate(lines):
        if "Calendar Date" in line:
            header_at = i
            break
    if header_at is None:
        raise RuntimeError("Horizons vector response has no header:\n" + text[:2000])
    names = [parts[0] for part in lines[header_at].split(",")
             if (parts := part.strip().split())]
    rows = []
    for line in lines[header_at + 1:]:
        if line.strip().startswith("$$EOE"):
            break
        if len(line.strip()) < 10 or not line.strip()[0].isdigit():
            continue
        fields = [field.strip() for field in line.split(",")]
        if len(fields) < len(names):
            fields += [""] * (len(names) - len(fields))
        raw = dict(zip(names, fields))
        jd = parse_float(raw.get("JDTDB", "")) or parse_float(raw.get("JD", ""))
        xyz = (parse_float(raw.get("X", "")), parse_float(raw.get("Y", "")),
               parse_float(raw.get("Z", "")))
        if jd is not None and all(v is not None for v in xyz):
            rows.append((jd, xyz))
    return rows


def unit_vector_ra_dec(ra_deg, dec_deg):
    ra, dec = math.radians(ra_deg), math.radians(dec_deg)
    return (math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra),
            math.sin(dec))


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _norm(v):
    length = math.sqrt(_dot(v, v))
    return tuple(c / length for c in v) if length > 0 else v


def wrap180(deg):
    return (deg + 180.0) % 360.0 - 180.0


def ecliptic_lon_deg(vec_equatorial):
    """Approximate ecliptic longitude (fixed obliquity); discovery only."""
    eps = math.radians(OBLIQUITY_DEG)
    x, y, z = vec_equatorial
    y_ecl = math.cos(eps) * y + math.sin(eps) * z
    return math.degrees(math.atan2(y_ecl, x)) % 360.0


def derived_planet_geometry(sun_row, planet_row):
    """Elongation, east flag, phase angle from Horizons directions only."""
    p_dir = unit_vector_ra_dec(planet_row["ra_app_deg"], planet_row["dec_app_deg"])
    s_dir = unit_vector_ra_dec(sun_row["ra_app_deg"], sun_row["dec_app_deg"])
    elongation = math.degrees(math.acos(max(-1.0, min(1.0, _dot(p_dir, s_dir)))))
    east = wrap180(planet_row["ecl_lon_deg"] - sun_row["ecl_lon_deg"]) > 0.0
    p_pos = tuple(planet_row["delta_au"] * AU_KM * c for c in p_dir)
    s_pos = tuple(sun_row["delta_au"] * AU_KM * c for c in s_dir)
    to_sun = _norm(tuple(s_pos[i] - p_pos[i] for i in range(3)))
    to_obs = _norm(tuple(-c for c in p_pos))
    phase = math.degrees(math.acos(max(-1.0, min(1.0, _dot(to_sun, to_obs)))))
    return {
        "elongation_deg": round(elongation, 4),
        "elongation_east": bool(east),
        "phase_angle_deg": round(phase, 4),
        "illuminated_fraction": round(0.5 * (1.0 + math.cos(math.radians(phase))), 6),
    }


def discover_instants(client):
    """Pick key dates from daily geocentric vector series (2025-2027)."""
    start = datetime(2025, 1, 1, tzinfo=timezone.utc)
    stop = datetime(2027, 12, 31, tzinfo=timezone.utc)
    series = {}
    for key, command in (("sun", SUN_COMMAND), ("venus", "299"),
                         ("mercury", "199"), ("mars", "499")):
        series[key] = client.vectors(command, start, stop, 1)
    sun_lon = {jd: ecliptic_lon_deg(v) for jd, v in series["sun"]}

    def signed_elongs(key):
        return [(jd, wrap180(ecliptic_lon_deg(v) - sun_lon[jd]))
                for jd, v in series[key] if jd in sun_lon]

    def jd_to_dt(jd):
        epoch = julian_date_utc(datetime(2000, 1, 1, tzinfo=timezone.utc))
        return datetime(2000, 1, 1, tzinfo=timezone.utc) + timedelta(days=jd - epoch)

    def in_years(jd, years):
        return jd_to_dt(jd).year in years

    def best(key, years, mode):
        cands = [(jd, e) for jd, e in signed_elongs(key) if in_years(jd, years)]
        if mode == "east":
            return max(cands, key=lambda p: p[1])
        if mode == "west":
            return min(cands, key=lambda p: p[1])
        return min(cands, key=lambda p: abs(p[1]))

    found = {}

    def at(label, jd, hour):
        day = jd_to_dt(jd)
        found[label] = datetime(day.year, day.month, day.day, hour, 0,
                                tzinfo=timezone.utc)

    def angular_elongs(key):
        """True Sun-planet angle from the daily vectors (conjunctions sit
        up to ~8 deg off the ecliptic, so longitude alone is not enough)."""
        out = []
        sun_by_jd = dict(series["sun"])
        for jd, vec in series[key]:
            sun_vec = sun_by_jd.get(jd)
            if sun_vec is None:
                continue
            cosang = _dot(_norm(vec), _norm(sun_vec))
            out.append((jd, math.degrees(math.acos(max(-1.0, min(1.0, cosang))))))
        return out

    def best_angular(key, years):
        cands = [(jd, e) for jd, e in angular_elongs(key) if in_years(jd, years)]
        return min(cands, key=lambda p: p[1])

    jd_v_east, e_v_east = best("venus", (2026,), "east")
    at("venus_evening_star", jd_v_east, 19)
    jd_v_west, e_v_west = best("venus", (2025,), "west")
    at("venus_morning_star", jd_v_west, 3)
    jd_v_conj, e_v_conj = best_angular("venus", (2025, 2026))
    at("venus_conjunction", jd_v_conj, 12)
    jd_m_east, e_m_east = best("mercury", (2026,), "east")
    at("mercury_evening", jd_m_east, 18)
    jd_m_west, e_m_west = best("mercury", (2026,), "west")
    at("mercury_morning", jd_m_west, 4)
    jd_m_conj, e_m_conj = best_angular("mercury", (2026,))
    at("mercury_conjunction", jd_m_conj, 12)

    # Mars: opposition = elongation nearest 180 deg in 2026-2027; the
    # retrograde run is the longest stretch of decreasing longitude
    # around it. Samples every 10 days inside the run must show the
    # longitude decreasing week over week in the stored references.
    elong_abs = [(jd, abs(e)) for jd, e in signed_elongs("mars")
                 if 2026 <= jd_to_dt(jd).year <= 2027]
    jd_opp, _ = max(elong_abs, key=lambda p: p[1])
    at("mars_opposition", jd_opp, 21)
    mars_days = sorted((jd, ecliptic_lon_deg(v)) for jd, v in series["mars"])
    window = [(jd, lon) for jd, lon in mars_days
              if abs(jd - jd_opp) <= 60.0]
    unwrapped = []
    offset = 0.0
    prev = None
    for jd, lon in window:
        if prev is not None:
            if lon - prev < -180.0:
                offset += 360.0
            elif lon - prev > 180.0:
                offset -= 360.0
        unwrapped.append((jd, lon + offset))
        prev = lon
    # Longest decreasing run (daily steps) containing the opposition.
    best_run = None
    run_start = 0
    for i in range(1, len(unwrapped) + 1):
        if i == len(unwrapped) or unwrapped[i][1] >= unwrapped[i - 1][1]:
            if best_run is None or (i - run_start) > (best_run[1] - best_run[0]):
                best_run = (run_start, i - 1)
            run_start = i
    lo, hi = best_run
    run = unwrapped[lo:hi + 1]
    picks = [run[2], run[12], run[22], run[min(32, len(run) - 1)]]
    for idx, (jd, _lon) in enumerate(picks, start=1):
        at(f"mars_retrograde_{idx}", jd, 21)

    # Jupiter / Saturn oppositions in 2026 (daily series for 2026 only).
    start26 = datetime(2026, 1, 1, tzinfo=timezone.utc)
    stop26 = datetime(2026, 12, 31, tzinfo=timezone.utc)
    sun26 = {jd: ecliptic_lon_deg(v) for jd, v in
             client.vectors(SUN_COMMAND, start26, stop26, 1)}
    for key, command, label in (("jupiter", "599", "jupiter_opposition"),
                                ("saturn", "699", "saturn_opposition")):
        rows = client.vectors(command, start26, stop26, 1)
        cands = [(jd, abs(wrap180(ecliptic_lon_deg(v) - sun26[jd])))
                 for jd, v in rows if jd in sun26]
        jd_best, _ = max(cands, key=lambda p: p[1])
        at(label, jd_best, 21)

    notes = {
        "venus_evening_star": f"greatest eastern elongation 2026 ({e_v_east:.1f} deg)",
        "venus_morning_star": f"greatest western elongation 2025 ({e_v_west:.1f} deg)",
        "venus_conjunction": f"smallest angular elongation 2025-2026 ({e_v_conj:.1f} deg, daily vectors)",
        "mercury_evening": f"greatest eastern elongation 2026 ({e_m_east:.1f} deg)",
        "mercury_morning": f"greatest western elongation 2026 ({e_m_west:.1f} deg)",
        "mercury_conjunction": f"smallest angular elongation 2026 ({e_m_conj:.1f} deg, daily vectors)",
        "mars_opposition": "elongation nearest 180 deg, 2026-2027",
        "mars_retrograde_1..4": f"decreasing-longitude run of {len(run)} days around Mars opposition, 10-day samples",
        "jupiter_opposition": "elongation nearest 180 deg, 2026",
        "saturn_opposition": "elongation nearest 180 deg, 2026",
    }
    return found, notes


def fixed_instants():
    """(label, UTC datetime, lat_deg, lon_deg) coverage instants."""
    utc = timezone.utc
    return [
        ("season_june_solstice", datetime(2026, 6, 21, 20, 0, tzinfo=utc), 49.0, 16.0),
        ("season_december_solstice", datetime(2026, 12, 21, 17, 0, tzinfo=utc), 49.0, 16.0),
        ("equator_equinox", datetime(2026, 9, 22, 1, 0, tzinfo=utc), 0.0, 16.0),
        ("southern_latitude", datetime(2026, 1, 15, 20, 0, tzinfo=utc), -35.0, 16.0),
        ("arctic_midnight_sun", datetime(2026, 6, 21, 22, 0, tzinfo=utc), 69.6, 16.0),
        ("year_1950", datetime(1950, 7, 15, 20, 0, tzinfo=utc), 49.0, 16.0),
        ("year_1900", datetime(1900, 7, 15, 20, 0, tzinfo=utc), 49.0, 16.0),
        ("year_2050", datetime(2050, 7, 15, 20, 0, tzinfo=utc), 49.0, 16.0),
        ("year_2100", datetime(2100, 7, 15, 20, 0, tzinfo=utc), 49.0, 16.0),
        ("midday_below_horizon", datetime(2026, 1, 15, 12, 0, tzinfo=utc), 49.0, 16.0),
        ("outer_planets_control", datetime(2026, 9, 15, 1, 0, tzinfo=utc), 49.0, 16.0),
        ("autumn_evening", datetime(2026, 10, 10, 18, 30, tzinfo=utc), 49.0, 16.0),
    ]


def fetch_position(client, label, dt, lat_deg, lon_deg):
    """Observer rows for the Sun and all planets at one instant."""
    sun_row = client.instant(SUN_COMMAND, dt, lat_deg, lon_deg)
    planets = {}
    derived = {}
    for key, command in PLANET_COMMANDS.items():
        row = client.instant(command, dt, lat_deg, lon_deg)
        planets[key] = {
            "ra_ast_deg": row["ra_ast_deg"], "dec_ast_deg": row["dec_ast_deg"],
            "ra_app_deg": row["ra_app_deg"], "dec_app_deg": row["dec_app_deg"],
            "az_deg": row["az_deg"], "el_deg": row["el_deg"],
            "apmag": row["apmag"], "delta_au": row["delta_au"],
            "ecl_lon_deg": row["ecl_lon_deg"], "ecl_lat_deg": row["ecl_lat_deg"],
        }
        derived[key] = derived_planet_geometry(sun_row, row)
    return {
        "label": label,
        "dt_utc": fmt_dt(dt),
        "jd_utc": julian_date_utc(dt),
        "lat_deg": lat_deg,
        "lon_deg": lon_deg,
        "sun": {
            "ra_ast_deg": sun_row["ra_ast_deg"], "dec_ast_deg": sun_row["dec_ast_deg"],
            "ra_app_deg": sun_row["ra_app_deg"], "dec_app_deg": sun_row["dec_app_deg"],
            "az_deg": sun_row["az_deg"], "el_deg": sun_row["el_deg"],
            "delta_au": sun_row["delta_au"],
            "ecl_lon_deg": sun_row["ecl_lon_deg"], "ecl_lat_deg": sun_row["ecl_lat_deg"],
        },
        "planets": planets,
        "derived": derived,
    }


MOON_COMMANDS = {
    "io": "501",
    "europa": "502",
    "ganymede": "503",
    "callisto": "504",
}


def _instant_q(client, command, quantities, dt, lat_deg, lon_deg):
    rows = client.observer(command, quantities, dt,
                           dt + timedelta(minutes=1), "1m",
                           lat_deg, lon_deg)
    if not rows:
        raise RuntimeError(f"no Horizons row for command {command} at {dt}")
    return rows[0]


def _disc_fields(row):
    return {
        "ra_ast_deg": row["ra_ast_deg"], "dec_ast_deg": row["dec_ast_deg"],
        "ra_app_deg": row["ra_app_deg"], "dec_app_deg": row["dec_app_deg"],
        "delta_au": row["delta_au"],
        "ang_diam_arcsec": row["ang_diam_arcsec"],
        "illu_pct": row["illu_pct"],
        "sub_lon_deg": row["sub_lon_deg"],
        "sub_lat_deg": row["sub_lat_deg"],
        "np_ang_deg": row["np_ang_deg"],
        "np_dist": row["np_dist"],
        "pole_ra_deg": row["pole_ra_deg"],
        "pole_dec_deg": row["pole_dec_deg"],
    }


def _outer_disc_fields(row):
    entry = _disc_fields(row)
    entry["apmag"] = row["apmag"]
    return entry


def derived_moon_offset(moon_row, jupiter_row):
    """Tangent-plane offset of a moon from Jupiter (arcseconds) from the
    apparent places (quantity 2): dRA*cos(dec_jupiter), dDec."""
    east = wrap180(moon_row["ra_app_deg"] - jupiter_row["ra_app_deg"]) \
        * math.cos(math.radians(jupiter_row["dec_app_deg"])) * 3600.0
    north = (moon_row["dec_app_deg"] - jupiter_row["dec_app_deg"]) * 3600.0
    return {
        "offset_east_arcsec": round(east, 3),
        "offset_north_arcsec": round(north, 3),
        "separation_arcsec": round(math.hypot(east, north), 3),
    }


def derived_ring_lat_centric(saturn_row):
    """Planetocentric ring latitude B (deg) from the astrometric
    direction (quantity 1, ICRF) and the pole (quantity 32, J2000):
    asin(pole . -(direction)); positive = Earth north of the ring
    plane. Quantity 14 (ObsSub-LAT) is planetodetic instead and is
    stored alongside for cross-checking at the 2025 crossing."""
    direction = unit_vector_ra_dec(saturn_row["ra_ast_deg"],
                                   saturn_row["dec_ast_deg"])
    pole = unit_vector_ra_dec(saturn_row["pole_ra_deg"],
                              saturn_row["pole_dec_deg"])
    dot = -_dot(pole, direction)
    return round(math.degrees(math.asin(max(-1.0, min(1.0, dot)))), 5)


def telescope_instants():
    """(label, UTC datetime, lat_deg, lon_deg) for the telescope model:
    the Saturn ring-plane crossing of 2025-03-23 plus season/year spread
    (one southern-latitude instant for the position angles)."""
    utc = timezone.utc
    return [
        # Pre-2000 instants pinning Neptune's time-dependent
        # Mallama & Hilton Eq. 16 magnitude constant (plateau before
        # 1980, slope 1980-2000); APmag is stored per body below.
        ("telescope_1975_06_01",
         datetime(1975, 6, 1, 12, 0, tzinfo=utc), 49.0, 16.0),
        ("telescope_1990_06_01",
         datetime(1990, 6, 1, 12, 0, tzinfo=utc), 49.0, 16.0),
        ("saturn_ring_crossing_2025_03_23",
         datetime(2025, 3, 23, 12, 0, tzinfo=utc), 49.0, 16.0),
        ("telescope_2025_06_01",
         datetime(2025, 6, 1, 3, 0, tzinfo=utc), 49.0, 16.0),
        ("telescope_2026_01_15",
         datetime(2026, 1, 15, 20, 0, tzinfo=utc), 49.0, 16.0),
        ("telescope_2026_04_10",
         datetime(2026, 4, 10, 2, 0, tzinfo=utc), 49.0, 16.0),
        ("telescope_2026_07_15",
         datetime(2026, 7, 15, 20, 0, tzinfo=utc), 49.0, 16.0),
        ("telescope_2026_09_22_southern",
         datetime(2026, 9, 22, 1, 0, tzinfo=utc), -35.0, 16.0),
        ("telescope_2026_10_05",
         datetime(2026, 10, 5, 19, 0, tzinfo=utc), 49.0, 16.0),
        ("telescope_2027_02_20",
         datetime(2027, 2, 20, 3, 0, tzinfo=utc), 49.0, 16.0),
    ]


def discover_outer_instants(client):
    """Near-opposition and near-conjunction instants for Uranus/Neptune
    in 2026/2030/2031/2035 from 5-day geocentric vector sweeps
    (2025-2035); the stored instant is 20:00 UTC on the best day."""
    start = datetime(2025, 1, 1, tzinfo=timezone.utc)
    stop = datetime(2035, 12, 31, tzinfo=timezone.utc)
    epoch = julian_date_utc(datetime(2000, 1, 1, tzinfo=timezone.utc))

    def jd_to_dt(jd):
        return datetime(2000, 1, 1, tzinfo=timezone.utc) + timedelta(days=jd - epoch)

    sun = {jd: vec for jd, vec in client.vectors(SUN_COMMAND, start, stop, 5)}
    found = []
    for key, command in (("uranus", "799"), ("neptune", "899")):
        elongs = []
        for jd, vec in client.vectors(command, start, stop, 5):
            sun_vec = sun.get(jd)
            if sun_vec is None:
                continue
            cosang = _dot(_norm(vec), _norm(sun_vec))
            elongs.append((jd, math.degrees(math.acos(max(-1.0, min(1.0, cosang))))))
        for year in (2026, 2030, 2035):
            cands = [(jd, e) for jd, e in elongs if jd_to_dt(jd).year == year]
            jd_best, _ = max(cands, key=lambda p: p[1])
            day = jd_to_dt(jd_best)
            found.append((f"outer_{key}_opposition_{year}",
                          datetime(day.year, day.month, day.day, 20, 0, tzinfo=timezone.utc),
                          49.0, 16.0))
        for year in (2026, 2031, 2035):
            cands = [(jd, e) for jd, e in elongs if jd_to_dt(jd).year == year]
            jd_best, _ = min(cands, key=lambda p: p[1])
            day = jd_to_dt(jd_best)
            found.append((f"outer_{key}_conjunction_{year}",
                          datetime(day.year, day.month, day.day, 12, 0, tzinfo=timezone.utc),
                          49.0, 16.0))
    return found


def fetch_telescope_position(client, label, dt, lat_deg, lon_deg):
    """Observer rows for Jupiter, its moons and the disc bodies."""
    jupiter_row = _instant_q(client, "599", "1,2,13,17,20,32",
                             dt, lat_deg, lon_deg)
    moons = {}
    for key, command in MOON_COMMANDS.items():
        row = _instant_q(client, command, "1,2,20", dt, lat_deg, lon_deg)
        entry = {
            "ra_app_deg": row["ra_app_deg"], "dec_app_deg": row["dec_app_deg"],
            "ra_ast_deg": row["ra_ast_deg"], "dec_ast_deg": row["dec_ast_deg"],
            "delta_au": row["delta_au"],
        }
        entry.update(derived_moon_offset(row, jupiter_row))
        moons[key] = entry
    saturn_row = _instant_q(client, "699", "1,2,13,14,17,20,32",
                            dt, lat_deg, lon_deg)
    saturn = _disc_fields(saturn_row)
    saturn["ring_lat_centric_deg"] = derived_ring_lat_centric(saturn_row)
    return {
        "label": label,
        "dt_utc": fmt_dt(dt),
        "jd_utc": julian_date_utc(dt),
        "lat_deg": lat_deg,
        "lon_deg": lon_deg,
        "jupiter": _disc_fields(jupiter_row),
        "moons": moons,
        "saturn": saturn,
        "venus": _disc_fields(_instant_q(client, "299", "1,2,10,13,20",
                                         dt, lat_deg, lon_deg)),
        "mercury": _disc_fields(_instant_q(client, "199", "1,2,10,13,20",
                                           dt, lat_deg, lon_deg)),
        "mars": _disc_fields(_instant_q(client, "499", "1,2,10,13,17,20,32",
                                        dt, lat_deg, lon_deg)),
        "uranus": _outer_disc_fields(_instant_q(client, "799", "1,2,9,10,13,17,20,32",
                                                dt, lat_deg, lon_deg)),
        "neptune": _outer_disc_fields(_instant_q(client, "899", "1,2,9,10,13,17,20,32",
                                                 dt, lat_deg, lon_deg)),
    }


def run_telescope(output):
    client = Horizons()
    instants = telescope_instants() + discover_outer_instants(client)
    instants.sort(key=lambda item: item[1])
    print(f"{len(instants)} telescope instants; fetching observer rows ...")
    positions = []
    for label, dt, lat, lon in instants:
        print(f"  {label} {fmt_dt(dt)} lat {lat:g} lon {lon:g}")
        positions.append(fetch_telescope_position(client, label, dt, lat, lon))
    payload = {
        "generated_by": "tools/astronomy/fetch_planet_references.py --telescope",
        "source": "NASA JPL Horizons API (DE441), observer table, CENTER coord@399, SITE_COORD virtual places",
        "horizons_url": HORIZONS_URL,
        "quantities": "Jupiter 1,2,13,17,20,32; moons 501-504: 1,2,20; Saturn 1,2,13,14,17,20,32; Venus/Mercury 1,2,10,13,20; Mars 1,2,10,13,17,20,32 (Ang-diam arcsec, Illu% percent, NP.ang deg, ObsSub-LAT planetodetic deg, N.Pole-RA/DC deg J2000)",
        "derived": "moon offsets: tangent plane from apparent places vs Jupiter; ring_lat_centric_deg: asin(pole(Q32) . -dir_ast(Q1)) planetocentric B, computed in this script from Horizons values only",
        "instants": positions,
    }
    output.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {output} ({len(positions)} instants, {len(client.queries)} queries)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", default=None,
                        help="output JSON path (default: planet_references.json beside this script)")
    parser.add_argument("--telescope", action="store_true",
                        help="fetch only the telescope references (telescope_references.json); planet positions are not touched")
    parser.add_argument("--telescope-output", default=None,
                        help="telescope JSON path (default: telescope_references.json beside this script)")
    args = parser.parse_args()
    here = Path(__file__).resolve().parent
    if args.telescope:
        telescope_output = Path(args.telescope_output) if args.telescope_output \
            else here / "telescope_references.json"
        run_telescope(telescope_output)
        return
    output = Path(args.output) if args.output else here / "planet_references.json"

    client = Horizons()
    print("discovering key instants from daily vector tables ...")
    discovered, notes = discover_instants(client)
    instants = [(label, dt, 49.0, 16.0) for label, dt in sorted(discovered.items())]
    instants += fixed_instants()
    # Chronological order keeps the stored table readable.
    instants.sort(key=lambda item: item[1])
    print(f"{len(instants)} instants; fetching observer rows ...")
    positions = []
    for label, dt, lat, lon in instants:
        print(f"  {label} {fmt_dt(dt)} lat {lat:g} lon {lon:g}")
        positions.append(fetch_position(client, label, dt, lat, lon))

    payload = {
        "generated_by": "tools/astronomy/fetch_planet_references.py",
        "source": "NASA JPL Horizons API (DE441), observer table, CENTER coord@399, SITE_COORD virtual places",
        "horizons_url": HORIZONS_URL,
        "quantities": "1,2,4,9,20,31 (astrometric RA/Dec ICRF, apparent RA/Dec, az/el apparent airless, APmag, delta, ObsEcLon/Lat)",
        "discovery_notes": notes,
        "positions": positions,
    }
    output.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {output} ({len(positions)} instants, {len(client.queries)} queries)")


if __name__ == "__main__":
    main()
