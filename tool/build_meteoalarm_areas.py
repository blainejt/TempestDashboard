#!/usr/bin/env python3
# FB Changed (20261231): added this tool. It builds the bundled MeteoAlarm
# alert area file from the official MeteoAlarm Geocodes GeoJSON document. The
# warning Atom feeds name their areas by EMMA_ID geocode, and most feeds do not
# include polygon coordinates, so the app needs the official area polygons to
# match a location point to its warning areas. The input file is linked on the
# official MeteoAlarm redistribution hub:
# https://meteoalarm.org/en/live/page/redistribution-hub
# The tool uses only the Python standard library.

"""Build assets/map/meteoalarm_areas.json from the official geocodes file.

FB Changed (20261231): new tool. Usage:
  py -3 tool/build_meteoalarm_areas.py --source path/to/geocodes.json
The output is a compact JSON list of EMMA_ID areas. Each area carries its code,
country code, name and simplified polygons as [latitude, longitude] rings.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "assets" / "map" / "meteoalarm_areas.json"

# FB Changed (20261231): simplify away sub-kilometre boundary detail that does
# not change which warning area holds a station point. Coordinates are rounded
# to three decimal places, about 100 metres at European latitudes.
DEFAULT_TOLERANCE = 0.004
DEFAULT_PRECISION = 3


def simplify_ring(ring, tolerance):
    """Return one simplified closed ring without the repeated end point.

    FB Changed (20261231): this helper is new. It splits the ring at the point
    farthest from the first point, simplifies both halves with the
    Douglas-Peucker rule and joins them again.
    """
    points = []
    for point in ring:
        if (
            isinstance(point, (list, tuple))
            and len(point) >= 2
            and isinstance(point[0], (int, float))
            and isinstance(point[1], (int, float))
        ):
            item = (float(point[0]), float(point[1]))
            if not points or points[-1] != item:
                points.append(item)
    if len(points) > 1 and points[0] == points[-1]:
        points.pop()
    if len(points) <= 3:
        return points
    first = points[0]
    far_index = 1
    far_distance = -1.0
    for index, point in enumerate(points):
        dx = point[0] - first[0]
        dy = point[1] - first[1]
        distance = dx * dx + dy * dy
        if distance > far_distance:
            far_distance = distance
            far_index = index
    if far_index <= 0 or far_index >= len(points) - 1:
        far_index = len(points) // 2
    chain_a = points[: far_index + 1]
    chain_b = points[far_index:] + [points[0]]
    kept_a = _simplify_line(chain_a, tolerance)
    kept_b = _simplify_line(chain_b, tolerance)
    result = kept_a[:-1] + kept_b[:-1]
    return result


def _simplify_line(points, tolerance):
    """Douglas-Peucker line simplification.

    FB Changed (20261231): this helper is new. The tolerance is in degrees and
    the distance uses a flat latitude/longitude grid, which is enough for the
    small European warning areas.
    """
    if len(points) <= 2:
        return list(points)
    keep = [False] * len(points)
    keep[0] = True
    keep[-1] = True
    stack = [(0, len(points) - 1)]
    tolerance_sq = tolerance * tolerance
    while stack:
        start, end = stack.pop()
        if end - start <= 1:
            continue
        x1, y1 = points[start]
        x2, y2 = points[end]
        dx = x2 - x1
        dy = y2 - y1
        length_sq = dx * dx + dy * dy
        farthest = -1.0
        farthest_index = -1
        for index in range(start + 1, end):
            px, py = points[index]
            if length_sq == 0:
                distance_sq = (px - x1) * (px - x1) + (py - y1) * (py - y1)
            else:
                t = ((px - x1) * dx + (py - y1) * dy) / length_sq
                if t < 0:
                    t = 0.0
                elif t > 1:
                    t = 1.0
                qx = x1 + dx * t
                qy = y1 + dy * t
                distance_sq = (px - qx) * (px - qx) + (py - qy) * (py - qy)
            if distance_sq > farthest:
                farthest = distance_sq
                farthest_index = index
        if farthest > tolerance_sq:
            keep[farthest_index] = True
            stack.append((start, farthest_index))
            stack.append((farthest_index, end))
    return [point for index, point in enumerate(points) if keep[index]]


def round_ring(ring, precision):
    """Return one ring as rounded [latitude, longitude] pairs.

    FB Changed (20261231): this helper is new. The official GeoJSON stores
    [longitude, latitude]; the app stores [latitude, longitude]. Points that
    repeat after rounding are dropped so the output stays small.
    """
    result = []
    for lon, lat in ring:
        point = (round(lat, precision), round(lon, precision))
        if not result or result[-1] != point:
            result.append(point)
    if len(result) > 1 and result[0] == result[-1]:
        result.pop()
    if len(result) < 3:
        return []
    return [[lat, lon] for lat, lon in result]


def parse_polygons(geometry, tolerance, precision):
    """Return the polygon list of one GeoJSON Polygon or MultiPolygon.

    FB Changed (20261231): this helper is new. Each polygon is a list of rings
    and the first ring is the outer edge. A ring that becomes too small after
    simplification is dropped; a polygon with no outer ring is dropped too.
    """
    if not isinstance(geometry, dict):
        return []
    geometry_type = geometry.get("type")
    coordinates = geometry.get("coordinates")
    if not isinstance(coordinates, list):
        return []
    raw_polygons = []
    if geometry_type == "Polygon":
        raw_polygons = [coordinates]
    elif geometry_type == "MultiPolygon":
        raw_polygons = coordinates
    else:
        return []
    polygons = []
    for raw_polygon in raw_polygons:
        if not isinstance(raw_polygon, list) or not raw_polygon:
            continue
        rings = []
        for ring_index, raw_ring in enumerate(raw_polygon):
            if not isinstance(raw_ring, list):
                continue
            simplified = simplify_ring(raw_ring, tolerance)
            rounded = round_ring(simplified, precision)
            if not rounded:
                continue
            if ring_index == 0:
                rings.append(rounded)
            elif rings:
                # FB Changed (20261231): keep a hole ring only after its outer
                # ring, so the even-odd point test stays correct.
                rings.append(rounded)
        if rings:
            polygons.append(rings)
    return polygons


def build_areas(source_path, tolerance, precision):
    """Return the compact area document from the official GeoJSON file.

    FB Changed (20261231): this helper is new. Only features with a valid
    EMMA_ID code, country and a usable polygon are kept. A bad feature is
    skipped with a note on stderr so one strange polygon cannot stop the build.
    """
    with open(source_path, "r", encoding="utf-8") as handle:
        document = json.load(handle)
    features = document.get("features") if isinstance(document, dict) else None
    if not isinstance(features, list):
        raise ValueError("The source file has no GeoJSON features list.")
    areas = []
    skipped = 0
    for feature in features:
        if not isinstance(feature, dict):
            skipped += 1
            continue
        properties = feature.get("properties")
        if not isinstance(properties, dict):
            skipped += 1
            continue
        code = properties.get("code")
        country = properties.get("country")
        area_type = properties.get("type")
        name = properties.get("name", "")
        if (
            not isinstance(code, str)
            or not code.strip()
            or not isinstance(country, str)
            or not country.strip()
            or area_type != "EMMA_ID"
        ):
            skipped += 1
            continue
        polygons = parse_polygons(
            feature.get("geometry"), tolerance, precision
        )
        if not polygons:
            skipped += 1
            continue
        areas.append(
            [
                code.strip().upper(),
                country.strip().upper(),
                name.strip() if isinstance(name, str) else "",
                polygons,
            ]
        )
    if not areas:
        raise ValueError("No usable MeteoAlarm areas were found.")
    areas.sort(key=lambda item: (item[1], item[0]))
    if skipped:
        print(
            "Skipped %d features with no usable EMMA_ID area." % skipped,
            file=sys.stderr,
        )
    return {
        "schema": "tempest.meteoalarm-areas/1",
        "source": "MeteoAlarm Geocodes",
        "areas": areas,
    }


def main(argv=None):
    """Parse the arguments, build the file and write it as compact JSON.

    FB Changed (20261231): this helper is new.
    """
    parser = argparse.ArgumentParser(
        description="Build the bundled MeteoAlarm alert area file."
    )
    parser.add_argument(
        "--source",
        required=True,
        help="Path to the official MeteoAlarm Geocodes JSON file.",
    )
    parser.add_argument(
        "--output",
        default=str(DEFAULT_OUTPUT),
        help="Output file. Default: %s" % DEFAULT_OUTPUT,
    )
    parser.add_argument(
        "--tolerance",
        type=float,
        default=DEFAULT_TOLERANCE,
        help="Simplification tolerance in degrees. Default: %.3f"
        % DEFAULT_TOLERANCE,
    )
    parser.add_argument(
        "--precision",
        type=int,
        default=DEFAULT_PRECISION,
        help="Coordinate decimal places. Default: %d" % DEFAULT_PRECISION,
    )
    args = parser.parse_args(argv)
    if args.tolerance < 0 or args.precision < 0 or args.precision > 6:
        parser.error("tolerance must be zero or more and precision 0 to 6.")
    try:
        document = build_areas(args.source, args.tolerance, args.precision)
        output = Path(args.output)
        output.parent.mkdir(parents=True, exist_ok=True)
        text = json.dumps(document, ensure_ascii=False, separators=(",", ":"))
        # FB Changed (20261231): open the output with a fixed newline, so the
        # tool works on Python 3.7 too. write_text has no newline argument there.
        with open(output, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(text + "\n")
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print("Could not build the MeteoAlarm areas: %s" % exc, file=sys.stderr)
        return 1
    print(
        "Wrote %d areas to %s (%d bytes)."
        % (len(document["areas"]), args.output, len(text) + 1)
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
