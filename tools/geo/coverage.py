"""Record release area definitions using local Census TIGER/Line and OSM data."""
import argparse
import json
from pathlib import Path
import subprocess
from xml.etree import ElementTree

import shapefile

from probe import REGIONS, inventory, source


def select(source, selector, tags):
    raw = subprocess.check_output(["osmium", "tags-filter", "-R", str(source),
                                   selector, "-f", "osm"])
    matches = []
    for item in ElementTree.fromstring(raw):
        properties = {tag.attrib["k"]: tag.attrib["v"] for tag in item.findall("tag")}
        if all(properties.get(key) == value for key, value in tags.items()):
            matches.append(item)
    if len(matches) != 1:
        raise ValueError(f"{selector}: expected one match, found {len(matches)}")
    return matches[0]


def municipal_area(cache, fetch):
    archive = cache / "tl_2025_30_place.zip"
    url = "https://www2.census.gov/geo/tiger/TIGER2025/PLACE/" + archive.name
    if fetch:
        source(url, archive)
    with shapefile.Reader(str(archive)) as reader:
        city, = (row for row in reader.iterShapeRecords() if row.record["GEOID"] == "3050200")
    if city.record["NAME"] != "Missoula":
        raise ValueError("unexpected TIGER/Line place")
    return {"url": url, "geoid": city.record["GEOID"],
            "source": inventory(archive), "crs": "EPSG:4269",
            "geometry": city.shape.__geo_interface__["type"],
            "bbox": list(city.shape.bbox), "points": len(city.shape.points),
            "land_m2": city.record["ALAND"], "water_m2": city.record["AWATER"]}


def coverage(cache, fetch):
    results = {}
    for region, (state, _) in REGIONS.items():
        source = cache / (state + "-latest.osm.pbf")
        timestamp = subprocess.check_output(["osmium", "fileinfo", "-g",
                                              "header.option.osmosis_replication_timestamp",
                                              str(source)], text=True).strip()
        center = select(source, "n/name=" + region.title(), {"place": "city"})
        results[region] = {
            "snapshot": timestamp, "center": {
                "osm_node": center.attrib["id"], "version": center.attrib["version"],
                "lat": float(center.attrib["lat"]), "lon": float(center.attrib["lon"])},
            "boundary": municipal_area(cache, fetch) if region == "missoula"
                        else {"geodesic_radius_m": 16093.44}}
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--fetch", action="store_true", help="download missing Census ZIP")
    args = parser.parse_args()
    print(json.dumps(coverage(args.cache, args.fetch), sort_keys=True, indent=2))
