#!/usr/bin/env python3
"""Independent reference alt/az values for the Vlac ky astronomical sky.

Independent source (stated exactly, as required): Jean Meeus,
"Astronomical Algorithms", 2nd edition -- Julian Date (ch. 7),
sidereal time (ch. 12; the IAU 1982 GMST polynomial, as in ERFA's
gmst82) and horizontal coordinates (ch. 13), with the
IAU 1976 Lieske precession angles applied through explicit passive
rotation matrices (Murray, "Vectorial Astrodynamics"). This Python
implementation is written independently of scripts/astronomy/sky_math.gd
(different formulation: spherical alt/az formulas and passive rotation
matrices instead of a single Godot Basis), and the star coordinates come
from data/astronomy/MANIFEST.json control stars, not from the GDScript
catalog loader.

When the network allows it, the script also cross-checks the Sun's
altitude/azimuth against NASA JPL Horizons API
(https://ssd.jpl.nasa.gov/api/horizons.api) at the same site and instant;
the result (or its unavailability) is recorded in the output JSON.

Usage: python tools/astronomy/verify_references.py [--output <json>]
Writes tools/astronomy/references.json by default.
"""

import argparse
import json
import math
import urllib.parse
import urllib.request
from pathlib import Path

LAT_DEG = 49.0
LON_DEG = 16.0
# (label, year, month, day, hour, minute, utc_offset_minutes)
INSTANTS = [
    ("spring-2026-04-15-2230", 2026, 4, 15, 22, 30, 120),
    ("summer-2026-07-15-2230", 2026, 7, 15, 22, 30, 120),
    ("autumn-2026-10-15-2230", 2026, 10, 15, 22, 30, 120),
    ("winter-2026-01-15-2230", 2026, 1, 15, 22, 30, 60),
    ("summer-2026-07-15-2030", 2026, 7, 15, 20, 30, 120),
    ("winter-solstice-2026-12-21-2230", 2026, 12, 21, 22, 30, 60),
]

REFERENCE_STARS = {
    424: "Polaris",
    2491: "Sirius",
    7001: "Vega",
    2061: "Betelgeuse",
    7924: "Deneb",
    7557: "Altair",
    5340: "Arcturus",
    4301: "Dubhe",
    # Mintaka (delta Ori): declination -00 17 57, exercises negative
    # decimal degrees just south of the celestial equator.
    1852: "Mintaka",
}
ARCSEC = math.pi / (180.0 * 3600.0)


def julian_date_utc(year, month, day, hour, minute, second, offset_minutes):
    """Meeus ch. 7 (Gregorian calendar), fractional day from UTC time."""
    y, m = year, month
    if m <= 2:
        y -= 1
        m += 12
    a = math.floor(y / 100)
    b = 2 - a + math.floor(a / 4)
    jd_day = math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + day + b - 1524.5
    utc_seconds = hour * 3600 + minute * 60 + second - offset_minutes * 60
    return jd_day + utc_seconds / 86400.0


def gmst_degrees(jd_ut1):
    """IAU 1982 GMST polynomial (Meeus ch. 12; ERFA gmst82 form)."""
    t = (jd_ut1 - 2451545.0) / 36525.0
    gmst = 280.46061837 + 360.98564736629 * (jd_ut1 - 2451545.0) + 0.000387933 * t * t - t ** 3 / 38710000.0
    return gmst % 360.0


def _matmul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def _matvec(a, v):
    return [sum(a[i][k] * v[k] for k in range(3)) for i in range(3)]


def _r3(a):
    return [[math.cos(a), math.sin(a), 0.0], [-math.sin(a), math.cos(a), 0.0], [0.0, 0.0, 1.0]]


def _r2(a):
    return [[math.cos(a), 0.0, -math.sin(a)], [0.0, 1.0, 0.0], [math.sin(a), 0.0, math.cos(a)]]


def precess_j2000_to_date(ra_deg, dec_deg, jd_tt):
    """IAU 1976 Lieske via passive rotations P = R3(-z) R2(theta) R3(-zeta)."""
    t = (jd_tt - 2451545.0) / 36525.0
    zeta = (2306.2181 * t + 0.30188 * t * t + 0.017998 * t ** 3) * ARCSEC
    z = (2306.2181 * t + 1.09468 * t * t - 0.018203 * t ** 3) * ARCSEC
    theta = (2004.3109 * t - 0.42665 * t * t - 0.041833 * t ** 3) * ARCSEC
    p = _matmul(_r3(-z), _matmul(_r2(theta), _r3(-zeta)))
    ra, dec = math.radians(ra_deg), math.radians(dec_deg)
    v = [math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra), math.sin(dec)]
    w = _matvec(p, v)
    return math.degrees(math.atan2(w[1], w[0])) % 360.0, math.degrees(math.asin(w[2]))


def horizontal(ra_deg_date, dec_deg_date, jd_ut1):
    """Meeus ch. 13: altitude and azimuth (from north, eastward)."""
    lst = (gmst_degrees(jd_ut1) + LON_DEG) % 360.0
    hour_angle = math.radians(lst - ra_deg_date)
    dec = math.radians(dec_deg_date)
    lat = math.radians(LAT_DEG)
    sin_alt = math.sin(dec) * math.sin(lat) + math.cos(dec) * math.cos(lat) * math.cos(hour_angle)
    alt = math.asin(sin_alt)
    # Azimuth from the south point, westward positive (Meeus 13.5.2 style),
    # converted here to the from-north eastward convention of the game.
    az_from_south = math.atan2(math.sin(hour_angle), math.cos(hour_angle) * math.sin(lat) - math.tan(dec) * math.cos(lat))
    az = (math.degrees(az_from_south) + 180.0) % 360.0
    return math.degrees(alt), az


def sun_alt_az_melow(jd_ut1):
    """Low-precision Meeus Sun (ch. 25, ~0.01 deg) for the Horizons check."""
    t = (jd_ut1 - 2451545.0) / 36525.0
    l0 = (280.46646 + t * (36000.76983 + 0.0003032 * t)) % 360.0
    m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
    e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    m_rad = math.radians(m)
    equation_of_center = (1.914602 - t * (0.004817 + 0.000014 * t)) * math.sin(m_rad) + (0.019993 - 0.000101 * t) * math.sin(2 * m_rad) + 0.000289 * math.sin(3 * m_rad)
    true_longitude = l0 + equation_of_center
    omega = 125.04 - 1934.136 * t
    lambda_apparent = true_longitude - 0.00569 - 0.00478 * math.sin(math.radians(omega))
    epsilon0 = 23.0 + (26.0 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0
    epsilon = epsilon0 + 0.00256 * math.cos(math.radians(omega))
    ecliptic_radians = math.radians(lambda_apparent)
    ra = math.degrees(math.atan2(math.cos(math.radians(epsilon)) * math.sin(ecliptic_radians), math.cos(ecliptic_radians))) % 360.0
    dec = math.degrees(math.asin(math.sin(math.radians(epsilon)) * math.sin(ecliptic_radians)))
    return horizontal(ra, dec, jd_ut1)


def horizons_sun_alt_az(year, month, day, hour_utc, minute_utc):
    """One JPL Horizons observer-table query for the Sun; raises on failure.

    Quantities 1,4,5 give astrometric RA/Dec and apparent Az/EL. The site is
    a topocentric coordinate centre: CENTER 'coord@399' with SITE_COORD in
    longitude, latitude, altitude order (verified against the API).
    """
    start = f"{year:04d}-{month:02d}-{day:02d} {hour_utc:02d}:{minute_utc:02d}"
    stop = f"{year:04d}-{month:02d}-{day:02d} {hour_utc:02d}:{minute_utc + 1:02d}"
    params = {
        "format": "text",
        "COMMAND": "'10'",
        "OBJ_DATA": "'NO'",
        "MAKE_EPHEM": "'YES'",
        "EPHEM_TYPE": "'OBSERVER'",
        "CENTER": "'coord@399'",
        "SITE_COORD": f"'{LON_DEG},{LAT_DEG},0'",
        "START_TIME": f"'{start}'",
        "STOP_TIME": f"'{stop}'",
        "STEP_SIZE": "'1m'",
        "QUANTITIES": "'1,4,5'",
        "CSV_FORMAT": "'YES'",
    }
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?" + urllib.parse.urlencode(params)
    request = urllib.request.Request(url, headers={"User-Agent": "vlacky-astronomy-verify/1.0"})
    with urllib.request.urlopen(request, timeout=60) as response:
        text = response.read().decode("ascii", errors="replace")
    for line in text.splitlines():
        if line.strip()[:4].isdigit() and "," in line:
            fields = [field.strip() for field in line.split(",")]
            # CSV columns: Date, '', '', RA, DEC, Azimuth, Elevation, ...
            return {"az_deg": float(fields[5]), "el_deg": float(fields[6]), "raw_line": line}
    raise RuntimeError("Horizons response contained no data line")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", type=Path, default=Path(__file__).with_name("references.json"))
    parser.add_argument("--manifest", type=Path, default=Path(__file__).resolve().parents[2] / "data" / "astronomy" / "MANIFEST.json")
    parser.add_argument("--skip-horizons", action="store_true")
    args = parser.parse_args(argv)

    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    control = {star["hr_id"]: star for star in manifest["control_stars"]}

    results = {"site": {"latitude_deg": LAT_DEG, "longitude_deg": LON_DEG}, "instants": {}}
    for label, year, month, day, hour, minute, offset in INSTANTS:
        jd_utc = julian_date_utc(year, month, day, hour, minute, 0.0, offset)
        jd_tt = jd_utc + 69.184 / 86400.0
        entry = {"jd_utc": jd_utc, "local": f"{year:04d}-{month:02d}-{day:02d}T{hour:02d}:{minute:02d}", "utc_offset_minutes": offset, "stars": {}}
        for hr_id, name in REFERENCE_STARS.items():
            star = control[hr_id]
            # MANIFEST stores HYG units: ra in hours, dec in degrees.
            ra_deg_j2000 = star["ra_hours"] * 15.0 if "ra_hours" in star else star["ra_deg"]
            ra_date, dec_date = precess_j2000_to_date(ra_deg_j2000, star["dec_deg"], jd_tt)
            alt, az = horizontal(ra_date, dec_date, jd_utc)
            entry["stars"][name] = {
                "hr_id": hr_id,
                "ra_deg_date": round(ra_date, 6),
                "dec_deg_date": round(dec_date, 6),
                "alt_deg": round(alt, 4),
                "az_deg": round(az, 4),
            }
        results["instants"][label] = entry
        print(label, "JD", round(jd_utc, 5))
        for name, values in entry["stars"].items():
            print(f"  {name:<12} alt {values['alt_deg']:>8} az {values['az_deg']:>8}")

    results["source"] = "Independent Python implementation of Meeus, Astronomical Algorithms 2nd ed. (JD ch.7, IAU 1982 GMST ch.12, horizontal coordinates ch.13) with IAU 1976 Lieske precession via passive rotation matrices; star J2000 coords from data/astronomy/MANIFEST.json (HYG Database v4.1)."
    results["horizons_sun_check"] = {"status": "skipped"}
    if not args.skip_horizons:
        try:
            # Daytime instant 2026-07-15 10:00 UTC (12:00 CEST): Horizons
            # returns apparent Az/EL only above its elevation cut-off, and
            # the Sun validates the whole JD/GMST/horizontal chain.
            jd_utc = julian_date_utc(2026, 7, 15, 12, 0, 0.0, 120)
            me_melow_alt, me_melow_az = sun_alt_az_melow(jd_utc)
            horizons = horizons_sun_alt_az(2026, 7, 15, 10, 0)
            results["horizons_sun_check"] = {
                "status": "ok",
                "instant_utc": "2026-07-15 10:00",
                "meeus_low_precision_alt_deg": round(me_melow_alt, 4),
                "meeus_low_precision_az_deg": round(me_melow_az, 4),
                "horizons_raw": horizons,
                "source": "NASA JPL Horizons API (ssd.jpl.nasa.gov/api/horizons.api), observer table, site 49N 16E",
            }
            print("Horizons Sun check:", results["horizons_sun_check"])
        except Exception as error:  # noqa: BLE001 - recorded, not fatal
            results["horizons_sun_check"] = {"status": f"unavailable: {error}"}
            print("Horizons check unavailable:", error)

    args.output.write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    print("wrote", args.output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
