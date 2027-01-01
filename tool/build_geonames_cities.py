#!/usr/bin/env python3
"""
Builds a compact gzip-compressed offline world cities database from official
GeoNames dumps (`cities15000.zip`, `countryInfo.txt`, `alternateNamesV2.zip`).

Attribution: Data provided by GeoNames (https://www.geonames.org/) under
the Creative Commons Attribution 4.0 License (CC BY 4.0).

Output format (`assets/data/cities.tsv.gz`, UTF-8, LF):
  #GEONAMES_CITIES_V1
  @C<TAB><countryEn><TAB><countryAr>
  @Z<TAB><ianaTimeZoneId>
  @D
  <nameAr><TAB><nameEn><TAB><countryIdx><TAB><lat*10000><TAB><lon*10000><TAB><tzIdx>

Cities are sorted by population descending so prefix/relevance search stays fast.
Uses Python standard library only (no external packages required).
"""

from __future__ import annotations

import argparse
import gzip
import io
import os
import sys
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path
from typing import Dict, List, Optional, Tuple

GEONAMES_BASE = "https://download.geonames.org/export/dump"
CITIES_ZIP_NAME = "cities15000.zip"
CITIES_TXT_NAME = "cities15000.txt"
COUNTRY_INFO_NAME = "countryInfo.txt"
ALT_NAMES_ZIP_NAME = "alternateNamesV2.zip"
ALT_NAMES_TXT_NAME = "alternateNamesV2.txt"
FORMAT_HEADER = "#GEONAMES_CITIES_V1"


def download_file(url: str, dest: Path, retries: int = 3, timeout: int = 180) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size > 0:
        print(f"Using cached {dest} ({dest.stat().st_size:,} bytes)")
        return

    tmp = dest.with_suffix(dest.suffix + ".part")
    for attempt in range(1, retries + 1):
        try:
            print(f"Downloading {url} (attempt {attempt}/{retries})...")
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "DawhatAlWilayahGeoNamesBuilder/1.0"},
            )
            with urllib.request.urlopen(req, timeout=timeout) as resp, open(
                tmp, "wb"
            ) as out:
                while True:
                    chunk = resp.read(1024 * 256)
                    if not chunk:
                        break
                    out.write(chunk)
            os.replace(tmp, dest)
            print(f"Downloaded {dest.name} ({dest.stat().st_size:,} bytes)")
            return
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            if tmp.exists():
                tmp.unlink(missing_ok=True)
            if attempt == retries:
                raise RuntimeError(f"Failed to download {url}: {exc}") from exc
            wait_sec = 3 * attempt
            print(f"Download error ({exc}); retrying in {wait_sec}s...")
            time.sleep(wait_sec)


def clean_field(value: str) -> str:
    return value.replace("\t", " ").replace("\r", " ").replace("\n", " ").strip()


def load_countries(country_info_path: Path) -> Tuple[Dict[str, str], Dict[int, str]]:
    """Returns (isoCode -> englishName, countryGeonameId -> isoCode)."""
    iso_to_en: Dict[str, str] = {}
    gid_to_iso: Dict[int, str] = {}

    with open(country_info_path, "r", encoding="utf-8") as f:
        for line in f:
            if not line or line.startswith("#"):
                continue
            cols = line.rstrip("\n").split("\t")
            if len(cols) < 17:
                continue
            iso = clean_field(cols[0])
            en_name = clean_field(cols[4])
            gid_str = clean_field(cols[16])
            if not iso or not en_name:
                continue
            iso_to_en[iso] = en_name
            if gid_str.isdigit():
                gid_to_iso[int(gid_str)] = iso
    return iso_to_en, gid_to_iso


def load_cities(
    cities_zip_path: Path,
    min_pop: int,
) -> Dict[int, Tuple[str, float, float, str, str, int]]:
    """Returns geonameId -> (nameEn, lat, lon, countryCode, tzId, population)."""
    cities: Dict[int, Tuple[str, float, float, str, str, int]] = {}

    with zipfile.ZipFile(cities_zip_path, "r") as zf:
        with zf.open(CITIES_TXT_NAME, "r") as raw:
            reader = io.TextIOWrapper(raw, encoding="utf-8", errors="replace")
            for line in reader:
                cols = line.rstrip("\n").split("\t")
                if len(cols) < 18:
                    continue
                gid_str = cols[0]
                if not gid_str.isdigit():
                    continue
                gid = int(gid_str)
                try:
                    pop = int(cols[14]) if cols[14] else 0
                except ValueError:
                    pop = 0
                if pop < min_pop:
                    continue
                try:
                    lat = float(cols[4])
                    lon = float(cols[5])
                except ValueError:
                    continue
                if not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
                    continue
                name_en = clean_field(cols[1]) or clean_field(cols[2])
                country_code = clean_field(cols[8])
                tz_id = clean_field(cols[17])
                if not name_en:
                    continue
                cities[gid] = (name_en, lat, lon, country_code, tz_id, pop)
    return cities


def _name_rank(is_preferred: bool, is_short: bool, is_colloquial: bool, is_historic: bool) -> int:
    # Higher rank wins.
    score = 0
    if is_preferred:
        score += 100
    if not is_historic:
        score += 30
    if not is_colloquial:
        score += 20
    if not is_short:
        score += 5
    return score


def load_arabic_names(
    alt_names_zip_path: Path,
    target_gids: set[int],
) -> Dict[int, str]:
    """Streams alternateNamesV2.zip without extracting it to disk."""
    best: Dict[int, Tuple[int, str]] = {}

    with zipfile.ZipFile(alt_names_zip_path, "r") as zf:
        with zf.open(ALT_NAMES_TXT_NAME, "r") as raw:
            reader = io.TextIOWrapper(raw, encoding="utf-8", errors="replace")
            for line in reader:
                cols = line.rstrip("\n").split("\t")
                if len(cols) < 4:
                    continue
                if cols[2] != "ar":
                    continue
                gid_str = cols[1]
                if not gid_str.isdigit():
                    continue
                gid = int(gid_str)
                if gid not in target_gids:
                    continue
                alt_name = clean_field(cols[3])
                if not alt_name:
                    continue
                is_pref = len(cols) > 4 and cols[4] == "1"
                is_short = len(cols) > 5 and cols[5] == "1"
                is_coll = len(cols) > 6 and cols[6] == "1"
                is_hist = len(cols) > 7 and cols[7] == "1"
                if is_hist:
                    continue
                rank = _name_rank(is_pref, is_short, is_coll, is_hist)
                prev = best.get(gid)
                if prev is None or rank > prev[0]:
                    best[gid] = (rank, alt_name)

    return {gid: pair[1] for gid, pair in best.items()}


def write_database(
    output_path: Path,
    cities: Dict[int, Tuple[str, float, float, str, str, int]],
    arabic_names: Dict[int, str],
    iso_to_en: Dict[str, str],
    gid_to_iso: Dict[int, str],
) -> Tuple[int, int]:
    # Map ISO country code -> Arabic name (from alternateNamesV2 via country geonameId).
    iso_to_ar: Dict[str, str] = {}
    for c_gid, iso in gid_to_iso.items():
        ar = arabic_names.get(c_gid)
        if ar:
            iso_to_ar[iso] = ar

    country_index: Dict[str, int] = {}
    countries: List[Tuple[str, str]] = []
    tz_index: Dict[str, int] = {}
    timezones: List[str] = []

    def get_country_idx(iso: str) -> int:
        if iso in country_index:
            return country_index[iso]
        en = iso_to_en.get(iso, iso)
        ar = iso_to_ar.get(iso, "")
        idx = len(countries)
        countries.append((en, ar))
        country_index[iso] = idx
        return idx

    def get_tz_idx(tz_id: str) -> int:
        if not tz_id:
            return -1
        if tz_id in tz_index:
            return tz_index[tz_id]
        idx = len(timezones)
        timezones.append(tz_id)
        tz_index[tz_id] = idx
        return idx

    sorted_items = sorted(cities.items(), key=lambda kv: kv[1][5], reverse=True)

    lines: List[str] = [FORMAT_HEADER]
    rows: List[str] = []
    ar_count = 0

    for gid, (name_en, lat, lon, iso, tz_id, _pop) in sorted_items:
        name_ar = arabic_names.get(gid, "")
        if name_ar:
            ar_count += 1
        c_idx = get_country_idx(iso)
        tz_idx = get_tz_idx(tz_id)
        lat_i = int(round(lat * 10000.0))
        lon_i = int(round(lon * 10000.0))
        rows.append(f"{name_ar}\t{name_en}\t{c_idx}\t{lat_i}\t{lon_i}\t{tz_idx}")

    for en, ar in countries:
        lines.append(f"@C\t{en}\t{ar}")
    for tz_id in timezones:
        lines.append(f"@Z\t{tz_id}")
    lines.append("@D")
    lines.extend(rows)

    payload = ("\n".join(lines) + "\n").encode("utf-8")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = output_path.with_suffix(output_path.suffix + ".tmp")
    with gzip.open(tmp_path, "wb", compresslevel=9) as gz:
        gz.write(payload)
    os.replace(tmp_path, output_path)
    return len(rows), ar_count


def main() -> int:
    parser = argparse.ArgumentParser(description="Build offline GeoNames cities DB.")
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("assets/data/cities.tsv.gz"),
        help="Destination gzip TSV path.",
    )
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=Path("tool/.geonames_cache"),
        help="Directory for caching downloaded GeoNames files.",
    )
    parser.add_argument(
        "--min-pop",
        type=int,
        default=15000,
        help="Minimum city population (default: 15000).",
    )
    parser.add_argument(
        "--skip-if-populated",
        action="store_true",
        help="Skip downloading if output file is already larger than 50 KB.",
    )
    args = parser.parse_args()

    if args.skip_if_populated and args.output.exists() and args.output.stat().st_size > 50_000:
        print(
            f"Output {args.output} already populated "
            f"({args.output.stat().st_size:,} bytes); skipping."
        )
        return 0

    cities_zip = args.cache_dir / CITIES_ZIP_NAME
    country_info = args.cache_dir / COUNTRY_INFO_NAME
    alt_names_zip = args.cache_dir / ALT_NAMES_ZIP_NAME

    download_file(f"{GEONAMES_BASE}/{CITIES_ZIP_NAME}", cities_zip)
    download_file(f"{GEONAMES_BASE}/{COUNTRY_INFO_NAME}", country_info)
    download_file(f"{GEONAMES_BASE}/{ALT_NAMES_ZIP_NAME}", alt_names_zip)

    print("Parsing country metadata...")
    iso_to_en, gid_to_iso = load_countries(country_info)

    print(f"Parsing cities (min population >= {args.min_pop:,})...")
    cities = load_cities(cities_zip, min_pop=args.min_pop)
    if len(cities) < 1000:
        print(
            f"ERROR: Unexpectedly low city count ({len(cities)}). Aborting.",
            file=sys.stderr,
        )
        return 1
    print(f"Loaded {len(cities):,} cities.")

    target_gids = set(cities.keys()) | set(gid_to_iso.keys())
    print("Streaming Arabic alternate names from alternateNamesV2.zip...")
    arabic_names = load_arabic_names(alt_names_zip, target_gids)

    print(f"Writing compressed database to {args.output}...")
    total_cities, ar_count = write_database(
        args.output,
        cities,
        arabic_names,
        iso_to_en,
        gid_to_iso,
    )
    size_bytes = args.output.stat().st_size
    print(
        f"Done! Cities: {total_cities:,}, with Arabic names: {ar_count:,}, "
        f"compressed size: {size_bytes:,} bytes ({size_bytes / 1024.0:.1f} KB)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
