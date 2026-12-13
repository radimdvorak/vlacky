#!/usr/bin/env python3
"""Development-only reference fetcher for the Sun/Moon model (Etapa II-A).

Queries the NASA JPL Horizons API (https://ssd.jpl.nasa.gov/api/horizons.api,
DE441 ephemeris, observer table at virtual SITE_COORD places) and stores the
results in tools/astronomy/sun_moon_references.json. The game itself never
uses the network or this file at runtime; tests/sun_moon_checks.gd reads the
stored values as independent ground truth.

What is fetched (all positions are topocentric observer values):
- Sun and Moon apparent RA/Dec, astrometric RA/Dec, azimuth/elevation and
  observer range at a set of instants: the exact 2026 phase moments and
  equinoxes/solstices (found here by interpolating Horizons ecliptic
  longitudes), waxing/waning crescents, a below-horizon instant, several
  latitudes (0, -35, 69.6N, 78N) and the extreme supported years 1900/2100.
- Derived geometry computed here from the Horizons directions only
  (illuminated fraction, phase angle, elongation, phase 0..1, position
  angle of the bright limb chi and parallactic angle q).
- One civil day of 2-minute samples per event case; rise/set/transit and
  twilight crossings are interpolated here from geocentric altitudes
  reconstructed from the Horizons topocentric directions and ranges, using
  the same public threshold definitions as the model (Sun -0.833 deg;
  Moon 0.7275*pi - 0.5667 deg; twilight -6/-12/-18 deg). Positions come
  from Horizons, so the test does not compare the GDScript ephemeris
  against itself.

Usage: python tools/astronomy/fetch_sun_moon_references.py [--output <json>]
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
EARTH_A_KM = 6378.1366
EARTH_F = 1.0 / 298.257223563
MOON_R_KM = 1737.4
SUN_R_KM = 695700.0

SUNRISE_ALT_DEG = -0.833  # apparent upper limb: -semidiameter - refraction
MOON_H0_COEF = 0.7275
MOON_H0_CONST_DEG = -0.5667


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


def gmst_deg(jd_ut1):
    """IAU 1982 GMST polynomial (Meeus ch. 12), degrees in [0, 360)."""
    t = (jd_ut1 - 2451545.0) / 36525.0
    return (280.46061837 + 360.98564736629 * (jd_ut1 - 2451545.0)
            + 0.000387933 * t * t - t ** 3 / 38710000.0) % 360.0


def parse_ra(text):
    """Horizons sexagesimal RA 'HH MM SS.ss' -> degrees."""
    parts = text.strip().split()
    if len(parts) < 3:
        return None
    return (float(parts[0]) * 15.0 + float(parts[1]) * 0.25
            + float(parts[2]) * (15.0 / 3600.0)) % 360.0


def parse_dec(text):
    """Horizons sexagesimal Dec '+DD MM SS.s' -> degrees."""
    parts = text.strip().split()
    if len(parts) < 3:
        return None
    sign = -1.0 if parts[0].startswith("-") else 1.0
    return sign * (abs(float(parts[0])) + float(parts[1]) / 60.0
                   + float(parts[2]) / 3600.0)


def parse_float(text):
    text = text.strip()
    return float(text) if text else None


def fmt_dt(dt):
    return dt.strftime("%Y-%m-%d %H:%M")


class Horizons:
    """Minimal Horizons observer-table client; records every query."""

    def __init__(self):
        self.queries = []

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
        url = HORIZONS_URL + "?" + urllib.parse.urlencode(params)
        self.queries.append({"url": url, "command": command,
                             "quantities": quantities,
                             "start": fmt_dt(start_dt), "stop": fmt_dt(stop_dt),
                             "step": step, "lat_deg": lat_deg,
                             "lon_deg": lon_deg, "alt_m": alt_m})
        request = urllib.request.Request(
            url, headers={"User-Agent": "vlacky-sun-moon-references/1.0"})
        with urllib.request.urlopen(request, timeout=90) as response:
            text = response.read().decode("ascii", errors="replace")
        return parse_table(text)

    def instant(self, command, dt, lat_deg, lon_deg):
        """One observer row at an exact UTC minute (quantities 1,2,4,20,31)."""
        rows = self.observer(command, "1,2,4,20,31", dt,
                              dt + timedelta(minutes=1), "1m",
                              lat_deg, lon_deg)
        if not rows:
            raise RuntimeError(f"no Horizons row for command {command} at {dt}")
        return rows[0]


def parse_table(text):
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
        row = {"dt_utc": when.replace(tzinfo=timezone.utc)}
        row["ra_ast_deg"] = parse_ra(raw.get("R.A._(ICRF)", ""))
        row["dec_ast_deg"] = parse_dec(raw.get("DEC__(ICRF)", ""))
        row["ra_app_deg"] = parse_ra(raw.get("R.A.__(a-app)", ""))
        row["dec_app_deg"] = parse_dec(raw.get("DEC_(a-app)", ""))
        row["az_deg"] = parse_float(raw.get("Azi_(a-app)", ""))
        row["el_deg"] = parse_float(raw.get("Elev_(a-app)", ""))
        row["delta_au"] = parse_float(raw.get("delta", ""))
        row["ecl_lon_deg"] = parse_float(raw.get("ObsEcLon", ""))
        row["ecl_lat_deg"] = parse_float(raw.get("ObsEcLat", ""))
        rows.append(row)
    return rows


def unit_vector_ra_dec(ra_deg, dec_deg):
    ra, dec = math.radians(ra_deg), math.radians(dec_deg)
    return (math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra),
            math.sin(dec))


def observer_geocentric_km(lat_deg, lon_deg, jd_utc):
    """Sea-level observer position in the equatorial-of-date frame (km)."""
    lat = math.radians(lat_deg)
    ecc2 = EARTH_F * (2.0 - EARTH_F)
    prime_vertical = EARTH_A_KM / math.sqrt(1.0 - ecc2 * math.sin(lat) ** 2)
    p = prime_vertical * math.cos(lat)
    z = prime_vertical * (1.0 - ecc2) * math.sin(lat)
    lst = math.radians((gmst_deg(jd_utc) + lon_deg) % 360.0)
    return (p * math.cos(lst), p * math.sin(lst), z)


def geocentric_alt_deg(row, jd_utc, lat_deg, lon_deg):
    """Geocentric altitude from a topocentric apparent row (RA/Dec+range)."""
    if row["ra_app_deg"] is None or row["delta_au"] is None:
        return None, None
    direction = unit_vector_ra_dec(row["ra_app_deg"], row["dec_app_deg"])
    range_km = row["delta_au"] * AU_KM
    obs = observer_geocentric_km(lat_deg, lon_deg, jd_utc)
    geo = tuple(obs[i] + range_km * direction[i] for i in range(3))
    dist = math.sqrt(sum(v * v for v in geo))
    ra_geo = math.degrees(math.atan2(geo[1], geo[0])) % 360.0
    dec_geo = math.degrees(math.asin(geo[2] / dist))
    lst = (gmst_deg(jd_utc) + lon_deg) % 360.0
    hour = math.radians(lst - ra_geo)
    phi, dec = math.radians(lat_deg), math.radians(dec_geo)
    sin_alt = (math.sin(dec) * math.sin(phi)
               + math.cos(dec) * math.cos(phi) * math.cos(hour))
    return math.degrees(math.asin(max(-1.0, min(1.0, sin_alt)))), dist


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0])


def _norm(v):
    length = math.sqrt(_dot(v, v))
    return tuple(c / length for c in v) if length > 0 else v


def derived_phase_geometry(sun_row, moon_row, jd_utc, lat_deg, lon_deg):
    """Illumination, elongation, chi and q from Horizons directions only."""
    m_dir = unit_vector_ra_dec(moon_row["ra_app_deg"], moon_row["dec_app_deg"])
    s_dir = unit_vector_ra_dec(sun_row["ra_app_deg"], sun_row["dec_app_deg"])
    m_pos = tuple(moon_row["delta_au"] * AU_KM * c for c in m_dir)
    s_pos = tuple(sun_row["delta_au"] * AU_KM * c for c in s_dir)
    to_sun = _norm(tuple(s_pos[i] - m_pos[i] for i in range(3)))
    to_obs = _norm(tuple(-m_pos[i] for i in range(3)))
    phase_angle = math.degrees(math.acos(max(-1.0, min(1.0, _dot(to_sun, to_obs)))))
    illum = 0.5 * (1.0 + math.cos(math.radians(phase_angle)))
    elongation = math.degrees(math.acos(max(-1.0, min(1.0, _dot(m_dir, s_dir)))))
    mean_elong = (moon_row["ecl_lon_deg"] - sun_row["ecl_lon_deg"]) % 360.0
    # Position angles in the tangent plane at the Moon (equatorial of date):
    # north = projection of the celestial pole, east = pole x moon direction.
    pole = (0.0, 0.0, 1.0)
    t_north = _norm(tuple(pole[i] - _dot(pole, m_dir) * m_dir[i] for i in range(3)))
    t_east = _norm(_cross(pole, m_dir))
    t_sun = _norm(tuple(s_dir[i] - _dot(s_dir, m_dir) * m_dir[i] for i in range(3)))
    chi = math.degrees(math.atan2(_dot(t_sun, t_east), _dot(t_sun, t_north))) % 360.0
    lst = math.radians((gmst_deg(jd_utc) + lon_deg) % 360.0)
    phi = math.radians(lat_deg)
    zenith = (math.cos(phi) * math.cos(lst), math.cos(phi) * math.sin(lst),
              math.sin(phi))
    t_zen = _norm(tuple(zenith[i] - _dot(zenith, m_dir) * m_dir[i] for i in range(3)))
    q = math.degrees(math.atan2(_dot(t_zen, t_east), _dot(t_zen, t_north))) % 360.0
    return {
        "illuminated_fraction": round(illum, 6),
        "phase_angle_deg": round(phase_angle, 4),
        "elongation_deg": round(elongation, 4),
        "phase": round(mean_elong / 360.0, 6),
        "waxing": mean_elong < 180.0,
        "position_angle_bright_limb_deg": round(chi, 4),
        "parallactic_angle_deg": round(q, 4),
    }


def _last_sunday(year, month):
    if month == 12:
        last = datetime(year, 12, 31)
    else:
        last = datetime(year, month + 1, 1) - timedelta(days=1)
    return last.day - ((last.weekday() + 1) % 7)


def eu_dst_offset_at_jd(jd_utc):
    """CEST (+120) from last Sunday of March 01:00 UTC to last Sunday of
    October 01:00 UTC (exclusive), else CET (+60)."""
    dt = datetime(2000, 1, 1, tzinfo=timezone.utc) + timedelta(
        days=jd_utc - julian_date_utc(datetime(2000, 1, 1, tzinfo=timezone.utc)))
    start = julian_date_utc(datetime(dt.year, 3, _last_sunday(dt.year, 3), 1,
                                     tzinfo=timezone.utc))
    end = julian_date_utc(datetime(dt.year, 10, _last_sunday(dt.year, 10), 1,
                                   tzinfo=timezone.utc))
    return 120 if start <= jd_utc < end else 60


def civil_day_window(year, month, day, utc_offset_minutes, use_eu_dst):
    """(start_jd_utc, end_jd_utc) of the local civil day."""
    def midnight_jd(y, m, d):
        if use_eu_dst:
            offset = eu_dst_offset_at_jd(
                julian_date_utc(datetime(y, m, d, tzinfo=timezone.utc)))
            for _ in range(3):
                jd = julian_date_utc(datetime(y, m, d, tzinfo=timezone.utc)) \
                    - offset / 1440.0
                new_offset = eu_dst_offset_at_jd(jd)
                if new_offset == offset:
                    break
                offset = new_offset
            return julian_date_utc(datetime(y, m, d, tzinfo=timezone.utc)) \
                - offset / 1440.0
        return julian_date_utc(datetime(y, m, d, tzinfo=timezone.utc)) \
            - utc_offset_minutes / 1440.0

    nxt = datetime(year, month, day, tzinfo=timezone.utc) + timedelta(days=1)
    return midnight_jd(year, month, day), midnight_jd(nxt.year, nxt.month, nxt.day)


def jd_to_dt(jd_utc):
    epoch = julian_date_utc(datetime(2000, 1, 1, tzinfo=timezone.utc))
    return datetime(2000, 1, 1, tzinfo=timezone.utc) + timedelta(days=jd_utc - epoch)


def find_crossings(samples, values):
    """Linear-interpolated zero crossings of values over sample JDs."""
    rises, sets = [], []
    for i in range(len(samples) - 1):
        a, b = values[i], values[i + 1]
        if a is None or b is None:
            continue
        if a < 0.0 <= b:
            frac = (0.0 - a) / (b - a)
            rises.append(samples[i] + frac * (samples[i + 1] - samples[i]))
        elif a >= 0.0 > b:
            frac = (0.0 - a) / (b - a)
            sets.append(samples[i] + frac * (samples[i + 1] - samples[i]))
    return rises, sets


def refine_extremum(samples, values, find_max):
    """Parabolic refinement around the extreme sample; (jd, value)."""
    clean = [(s, v) for s, v in zip(samples, values) if v is not None]
    if not clean:
        return None, None
    pick = max(clean, key=lambda p: p[1]) if find_max else min(clean, key=lambda p: p[1])
    idx = samples.index(pick[0])
    if 0 < idx < len(samples) - 1 and values[idx - 1] is not None \
            and values[idx + 1] is not None:
        y0, y1, y2 = values[idx - 1], values[idx], values[idx + 1]
        denom = y0 - 2.0 * y1 + y2
        if denom != 0.0:
            shift = 0.5 * (y0 - y2) / denom
            jd = samples[idx] + shift * (samples[idx + 1] - samples[idx])
            val = y1 - 0.25 * (y0 - y2) * shift
            return jd, val
    return pick[0], pick[1]


def pick_rise_set(rises, sets):
    """Civil-day summary from the Horizons-derived crossings directly:
    the FIRST rise and the FIRST set in the day, independently (a day
    may start with the body up and set in the morning)."""
    rise = rises[0] if rises else None
    sunset = sets[0] if sets else None
    return rise, sunset


def paired_rise_set(rises, sets):
    """Matched up-interval (first rise + first set after it), used here
    only for the Sun's day_length_hours."""
    rise = rises[0] if rises else None
    sunset = None
    if rise is not None:
        after = [s for s in sets if s > rise]
        sunset = after[0] if after else None
    elif sets:
        sunset = sets[0]
    return rise, sunset


def analyse_body(samples, geo_alts, dists_km, is_moon):
    """Rise/transit/set from geocentric altitudes and the h0 contract."""
    if is_moon:
        def threshold(dist):
            pi_deg = math.degrees(math.asin(EARTH_A_KM / dist)) if dist else 0.95
            return MOON_H0_COEF * pi_deg + MOON_H0_CONST_DEG
        diffs = [alt - threshold(dist) if alt is not None else None
                 for alt, dist in zip(geo_alts, dists_km)]
    else:
        diffs = [alt - SUNRISE_ALT_DEG if alt is not None else None
                 for alt in geo_alts]
    rises, sets = find_crossings(samples, diffs)
    rise, sunset = pick_rise_set(rises, sets)
    transit_jd, transit_alt = refine_extremum(samples, geo_alts, True)
    clean = [v for v in diffs if v is not None]
    always_up = not rises and not sets and clean and min(clean) > 0.0
    always_down = not rises and not sets and clean and max(clean) < 0.0
    return {
        "rise_jd_utc": rise, "set_jd_utc": sunset,
        "transit_jd_utc": transit_jd, "transit_alt_deg": transit_alt,
        "rises_jd_utc": rises, "sets_jd_utc": sets,
        "always_up": bool(always_up), "always_down": bool(always_down),
    }


def twilight_events(samples, geo_alts, threshold_deg):
    diffs = [alt - threshold_deg if alt is not None else None
             for alt in geo_alts]
    rises, sets = find_crossings(samples, diffs)
    return {"dawn_jd_utc": rises[0] if rises else None,
            "dusk_jd_utc": sets[0] if sets else None}


def fetch_event_day(client, year, month, day, lat_deg, lon_deg,
                    utc_offset_minutes, use_eu_dst):
    start_jd, end_jd = civil_day_window(year, month, day,
                                        utc_offset_minutes, use_eu_dst)
    start_dt = jd_to_dt(start_jd).replace(second=0, microsecond=0)
    end_dt = jd_to_dt(end_jd).replace(second=0, microsecond=0)
    series = {}
    for command, key in (("10", "sun"), ("301", "moon")):
        rows = client.observer(command, "1,2,4,20", start_dt, end_dt, "2m",
                               lat_deg, lon_deg)
        samples, alts, dists = [], [], []
        for row in rows:
            jd = julian_date_utc(row["dt_utc"])
            alt, dist = geocentric_alt_deg(row, jd, lat_deg, lon_deg)
            samples.append(jd)
            alts.append(alt)
            dists.append(dist)
        series[key] = (samples, alts, dists)
    sun_samples, sun_alts, sun_dists = series["sun"]
    moon_samples, moon_alts, moon_dists = series["moon"]
    sun = analyse_body(sun_samples, sun_alts, sun_dists, False)
    moon = analyse_body(moon_samples, moon_alts, moon_dists, True)
    midnight_jd, midnight_alt = refine_extremum(sun_samples, sun_alts, False)
    sun["solar_midnight_jd_utc"] = midnight_jd
    sun["solar_midnight_alt_deg"] = midnight_alt
    paired_rise, paired_set = paired_rise_set(sun["rises_jd_utc"],
                                              sun["sets_jd_utc"])
    if paired_rise is not None and paired_set is not None:
        sun["day_length_hours"] = (paired_set - paired_rise) * 24.0
    elif sun["always_up"]:
        sun["day_length_hours"] = 24.0
    elif sun["always_down"]:
        sun["day_length_hours"] = 0.0
    else:
        sun["day_length_hours"] = None
    sun["civil"] = twilight_events(sun_samples, sun_alts, -6.0)
    sun["nautical"] = twilight_events(sun_samples, sun_alts, -12.0)
    sun["astronomical"] = twilight_events(sun_samples, sun_alts, -18.0)
    return {"year": year, "month": month, "day": day,
            "lat_deg": lat_deg, "lon_deg": lon_deg,
            "utc_offset_minutes": None if use_eu_dst else utc_offset_minutes,
            "use_eu_dst": use_eu_dst,
            "day_start_jd_utc": start_jd, "day_end_jd_utc": end_jd,
            "sun": sun, "moon": moon}


def _unwrap_series(values):
    out, offset, prev = [], 0.0, None
    for value in values:
        if prev is not None:
            if value - prev < -180.0:
                offset += 360.0
            elif value - prev > 180.0:
                offset -= 360.0
        out.append(value + offset)
        prev = value
    return out


def _crossing_times(samples_jd, unwrapped, targets):
    """Interpolated JDs where the unwrapped series crosses each target."""
    found = {}
    for i in range(len(samples_jd) - 1):
        a, b = unwrapped[i], unwrapped[i + 1]
        for target in targets:
            if a < target <= b and target not in found:
                frac = (target - a) / (b - a) if b != a else 0.0
                found[target] = samples_jd[i] + frac * (samples_jd[i + 1]
                                                         - samples_jd[i])
    return found


def discover_phase_and_season_instants(client):
    """2026 phase moments (mean elongation 0/90/180/270) and equinoxes /
    solstices (apparent Sun longitude 0/90/180/270) from 3-hourly samples."""
    sun_jds, sun_lons, moon_lons = [], [], []
    for month in range(1, 13):
        start = datetime(2026, month, 1, tzinfo=timezone.utc)
        stop = datetime(2027, 1, 1, tzinfo=timezone.utc) if month == 12 \
            else datetime(2026, month + 1, 1, tzinfo=timezone.utc)
        sun_rows = client.observer("10", "31", start, stop, "3h", 49.0, 16.0)
        moon_rows = client.observer("301", "31", start, stop, "3h", 49.0, 16.0)
        by_time = {r["dt_utc"]: r["ecl_lon_deg"] for r in moon_rows}
        for row in sun_rows:
            if row["ecl_lon_deg"] is None or row["dt_utc"] not in by_time:
                continue
            sun_jds.append(julian_date_utc(row["dt_utc"]))
            sun_lons.append(row["ecl_lon_deg"])
            moon_lons.append(by_time[row["dt_utc"]])
    # Raw longitude difference unwrapped (rate ~12 deg/day, no aliasing).
    elong = _unwrap_series([(m - s) for s, m in zip(sun_lons, moon_lons)])
    base = math.floor(elong[0] / 360.0) * 360.0
    targets = [base + 90.0 * k for k in range(0, 40)]
    crossings = _crossing_times(sun_jds, elong, targets)
    kinds = ["new", "first_quarter", "full", "last_quarter"]
    phases = {}
    feb = julian_date_utc(datetime(2026, 2, 1, tzinfo=timezone.utc))
    for target, jd in sorted(crossings.items(), key=lambda kv: kv[1]):
        kind = kinds[int(round((target - base) / 90.0)) % 4]
        if jd > feb and kind not in phases:
            phases[kind] = jd
    sun_unwrapped = _unwrap_series(sun_lons)
    sun_base = math.ceil(sun_unwrapped[0] / 360.0) * 360.0
    season_targets = [sun_base + 90.0 * k for k in range(0, 5)]
    season_cross = _crossing_times(sun_jds, sun_unwrapped, season_targets)
    season_names = ["march_equinox", "june_solstice", "september_equinox",
                    "december_solstice"]
    seasons = {}
    for jd in season_cross.values():
        seasons.setdefault(len(seasons), jd)
    seasons = {name: jd for name, jd in zip(season_names,
                                             sorted(season_cross.values()))}
    return phases, seasons


def discover_moon_partial_day(client):
    """First March 2026 day at 49N/16E (CET) whose Moon has a rise but
    no set, or a set but no rise, in the civil day (summary fields)."""
    for day in range(1, 32):
        case = fetch_event_day(client, 2026, 3, day, 49.0, 16.0, 60, False)
        moon = case["moon"]
        if (moon["rise_jd_utc"] is None) != (moon["set_jd_utc"] is None):
            return case
    raise RuntimeError("no partial-moon day found in March 2026")


def _round_or_none(value, digits=6):
    return None if value is None else round(value, digits)


def _body_entry(row):
    return {
        "ra_ast_deg": _round_or_none(row["ra_ast_deg"]),
        "dec_ast_deg": _round_or_none(row["dec_ast_deg"]),
        "ra_app_deg": _round_or_none(row["ra_app_deg"]),
        "dec_app_deg": _round_or_none(row["dec_app_deg"]),
        "az_deg": _round_or_none(row["az_deg"]),
        "el_deg": _round_or_none(row["el_deg"]),
        "delta_au": _round_or_none(row["delta_au"], 9),
        "ecl_lon_deg": _round_or_none(row["ecl_lon_deg"]),
        "ecl_lat_deg": _round_or_none(row["ecl_lat_deg"]),
    }


def fetch_position(client, label, dt_utc, lat_deg, lon_deg):
    dt_utc = dt_utc.replace(second=0, microsecond=0)
    sun_row = client.instant("10", dt_utc, lat_deg, lon_deg)
    moon_row = client.instant("301", dt_utc, lat_deg, lon_deg)
    jd = julian_date_utc(dt_utc)
    entry = {
        "label": label,
        "jd_utc": round(jd, 9),
        "utc": fmt_dt(dt_utc),
        "lat_deg": lat_deg,
        "lon_deg": lon_deg,
        "sun": _body_entry(sun_row),
        "moon": _body_entry(moon_row),
    }
    if sun_row["ra_app_deg"] is not None and moon_row["ra_app_deg"] is not None:
        entry["derived"] = derived_phase_geometry(
            sun_row, moon_row, jd, lat_deg, lon_deg)
    return entry


def _best_moon_hour(client, target_dt, lat_deg, lon_deg):
    """Hour of the target UTC date with the highest Horizons Moon elevation."""
    day_start = target_dt.replace(hour=0, minute=0)
    rows = client.observer("301", "4", day_start,
                            day_start + timedelta(hours=23), "1h",
                            lat_deg, lon_deg)
    best = None
    for row in rows:
        if row["el_deg"] is None:
            continue
        if best is None or row["el_deg"] > best["el_deg"]:
            best = row
    return best["dt_utc"] if best else target_dt.replace(hour=12, minute=0)


def _jd_round_minutes(jd):
    return jd_to_dt(jd).replace(second=0, microsecond=0)


def utc_dt(year, month, day, hour=0, minute=0):
    return datetime(year, month, day, hour, minute, tzinfo=timezone.utc)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", type=Path,
                        default=Path(__file__).with_name(
                            "sun_moon_references.json"))
    args = parser.parse_args(argv)
    client = Horizons()

    phases, seasons = discover_phase_and_season_instants(client)
    print("phases:", {k: fmt_dt(_jd_round_minutes(v)) for k, v in phases.items()})
    print("seasons:", {k: fmt_dt(_jd_round_minutes(v)) for k, v in seasons.items()})

    positions = []
    for kind in ("new", "first_quarter", "full", "last_quarter"):
        positions.append(fetch_position(client, f"phase_{kind}",
                                        _jd_round_minutes(phases[kind]),
                                        49.0, 16.0))
    new_dt = _jd_round_minutes(phases["new"])
    positions.append(fetch_position(
        client, "crescent_waxing",
        _best_moon_hour(client, new_dt + timedelta(days=3), 49.0, 16.0),
        49.0, 16.0))
    positions.append(fetch_position(
        client, "crescent_waning",
        _best_moon_hour(client, new_dt - timedelta(days=3), 49.0, 16.0),
        49.0, 16.0))
    positions.append(fetch_position(client, "below_horizon",
                                    utc_dt(2026, 7, 15, 0, 0), 49.0, 16.0))
    for name, jd in seasons.items():
        positions.append(fetch_position(client, f"season_{name}",
                                        _jd_round_minutes(jd), 49.0, 16.0))
    positions.append(fetch_position(client, "general_day",
                                    utc_dt(2026, 7, 15, 10, 0), 49.0, 16.0))
    positions.append(fetch_position(client, "general_night",
                                    utc_dt(2026, 1, 15, 20, 0), 49.0, 16.0))
    positions.append(fetch_position(client, "general_evening",
                                    utc_dt(2026, 4, 15, 19, 30), 49.0, 16.0))
    for label, lat in (("lat_equator", 0.0), ("lat_35s", -35.0),
                       ("lat_69_6n", 69.6), ("lat_78n", 78.0)):
        positions.append(fetch_position(client, label,
                                        utc_dt(2026, 7, 15, 17, 0), lat, 16.0))
    positions.append(fetch_position(client, "year_1900",
                                    utc_dt(1900, 6, 15, 12, 0), 49.0, 16.0))
    positions.append(fetch_position(client, "year_2100",
                                    utc_dt(2100, 6, 15, 12, 0), 49.0, 16.0))
    positions.append(fetch_position(client, "year_1900_start",
                                    utc_dt(1900, 1, 1, 0, 0), 49.0, 16.0))
    positions.append(fetch_position(client, "year_2100_end",
                                    utc_dt(2100, 12, 31, 23, 0), 49.0, 16.0))

    partial = discover_moon_partial_day(client)
    print("moon partial day:", partial["year"], partial["month"],
          partial["day"], "rise:", partial["moon"]["rise_jd_utc"],
          "set:", partial["moon"]["set_jd_utc"])

    event_cases = [
        ("summer", 2026, 7, 15, 49.0, 16.0, 120, False),
        ("winter", 2026, 1, 15, 49.0, 16.0, 60, False),
        ("dst_spring", 2026, 3, 29, 49.0, 16.0, 0, True),
        ("dst_autumn", 2026, 10, 25, 49.0, 16.0, 0, True),
        ("polar_night_69", 2026, 12, 21, 69.6, 16.0, 60, False),
        ("midnight_sun_69", 2026, 6, 21, 69.6, 16.0, 120, False),
        ("polar_night_78", 2026, 12, 21, 78.0, 16.0, 60, False),
        ("midnight_sun_78", 2026, 6, 21, 78.0, 16.0, 120, False),
        ("southern_35s", 2026, 7, 15, -35.0, 16.0, 60, False),
        ("equator", 2026, 7, 15, 0.0, 16.0, 0, False),
        ("year_end", 2026, 12, 31, 49.0, 16.0, 60, False),
        ("new_year", 2027, 1, 1, 49.0, 16.0, 60, False),
    ]
    events = []
    for label, y, m, d, lat, lon, offset, dst in event_cases:
        case = fetch_event_day(client, y, m, d, lat, lon, offset, dst)
        case = {"label": label, **case}
        events.append(case)
        print("events", label, "sun rise:",
              None if case["sun"]["rise_jd_utc"] is None
              else fmt_dt(_jd_round_minutes(case["sun"]["rise_jd_utc"])))
    partial["label"] = "moon_partial_day"
    events.append(partial)

    result = {
        "source": {
            "description": "NASA JPL Horizons API observer ephemeris "
                           "(DE441), topocentric at virtual SITE_COORD "
                           "places (sea level); phase/season instants and "
                           "rise/set/twilight crossings derived in this "
                           "script from Horizons ecliptic longitudes and "
                           "geocentric altitudes reconstructed from "
                           "Horizons apparent RA/Dec and range.",
            "api": HORIZONS_URL,
            "commands": {"sun": "10", "moon": "301"},
            "quantities_instant": "1,2,4,20,31 (astrometric RA/Dec, "
                                  "apparent RA/Dec, Az/El, range, "
                                  "observer ecliptic lon/lat)",
            "quantities_events": "1,2,4,20 at 2-minute steps",
            "center": "coord@399, SITE_COORD lon,lat,alt_m",
            "thresholds_deg": {"sun_rise_set_geocentric": SUNRISE_ALT_DEG,
                               "moon_rise_set_geocentric":
                                   f"{MOON_H0_COEF}*pi + ({MOON_H0_CONST_DEG})",
                               "twilight": [-6.0, -12.0, -18.0]},
            "fetched_with": "tools/astronomy/fetch_sun_moon_references.py "
                            "(development only; never used at runtime)",
            "discovered_phases_jd_utc": phases,
            "discovered_seasons_jd_utc": seasons,
        },
        "positions": positions,
        "events": events,
        "queries": client.queries,
    }
    args.output.write_text(json.dumps(result, indent=2) + "\n",
                           encoding="utf-8")
    print("wrote", args.output, "positions", len(positions),
          "events", len(events), "queries", len(client.queries))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
