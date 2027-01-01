# FB Changed (20261231): added this test file. It checks the MeteoAlarm area
# builder: ring simplification, GeoJSON polygon and hole handling, bad feature
# skipping, the compact output schema and the command-line error checks.

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tool" / "build_meteoalarm_areas.py"


def _load_tool():
    spec = importlib.util.spec_from_file_location("build_meteoalarm_areas", SCRIPT)
    if spec is None or spec.loader is None:
        raise AssertionError("Cannot load tool/build_meteoalarm_areas.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class BuildMeteoAlarmAreasTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tool = _load_tool()

    def test_simplify_ring_keeps_shape_and_removes_closing_point(self) -> None:
        ring = [
            [0.0, 0.0],
            [0.0, 0.0001],
            [0.0, 10.0],
            [10.0, 10.0],
            [10.0, 0.0],
            [0.0, 0.0],
        ]
        result = self.tool.simplify_ring(ring, 0.01)
        self.assertEqual(result[0], (0.0, 0.0))
        self.assertEqual(result[-1], (10.0, 0.0))
        self.assertNotEqual(result[0], result[-1])
        self.assertGreaterEqual(len(result), 4)
        self.assertNotIn((0.0, 0.0001), result)

    def test_round_ring_uses_latitude_longitude_and_drops_bad_ring(self) -> None:
        ring = [
            (16.5, 47.8),
            (16.6, 47.8),
            (16.6, 47.9),
            (16.5, 47.9),
            (16.5, 47.8),
        ]
        result = self.tool.round_ring(ring, 3)
        self.assertEqual(
            result,
            [
                [47.8, 16.5],
                [47.8, 16.6],
                [47.9, 16.6],
                [47.9, 16.5],
            ],
        )
        self.assertEqual(
            self.tool.round_ring([(16.5, 47.8), (16.5, 47.8)], 3),
            [],
        )

    def test_parse_polygons_keeps_outer_ring_and_hole(self) -> None:
        geometry = {
            "type": "Polygon",
            "coordinates": [
                [
                    [16.4, 47.8],
                    [16.6, 47.8],
                    [16.6, 47.9],
                    [16.4, 47.9],
                    [16.4, 47.8],
                ],
                [
                    [16.45, 47.82],
                    [16.55, 47.82],
                    [16.55, 47.86],
                    [16.45, 47.86],
                    [16.45, 47.82],
                ],
            ],
        }
        polygons = self.tool.parse_polygons(geometry, 0.001, 3)
        self.assertEqual(len(polygons), 1)
        self.assertEqual(len(polygons[0]), 2)
        self.assertEqual(polygons[0][0][0], [47.8, 16.4])
        self.assertEqual(polygons[0][1][0], [47.82, 16.45])
        self.assertEqual(self.tool.parse_polygons({"type": "Point"}, 0.001, 3), [])

    def test_build_areas_skips_bad_features_and_sorts(self) -> None:
        square = [
            [16.4, 47.8],
            [16.6, 47.8],
            [16.6, 47.9],
            [16.4, 47.9],
            [16.4, 47.8],
        ]
        document = {
            "type": "FeatureCollection",
            "features": [
                {
                    "type": "Feature",
                    "properties": {"code": "de407", "country": "de", "name": " Lippe ", "type": "EMMA_ID"},
                    "geometry": {"type": "Polygon", "coordinates": [square]},
                },
                {
                    "type": "Feature",
                    "properties": {"code": "AT101", "country": "AT", "name": "Eisenstadt", "type": "EMMA_ID"},
                    "geometry": {"type": "Polygon", "coordinates": [square]},
                },
                {
                    "type": "Feature",
                    "properties": {"code": "NUTS1", "country": "AT", "type": "NUTS"},
                    "geometry": {"type": "Polygon", "coordinates": [square]},
                },
                {
                    "type": "Feature",
                    "properties": {"code": "AT102", "country": "AT", "type": "EMMA_ID"},
                    "geometry": {"type": "Polygon", "coordinates": []},
                },
            ],
        }
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "geocodes.json"
            source.write_text(json.dumps(document), encoding="utf-8")
            result = self.tool.build_areas(str(source), 0.004, 3)
        self.assertEqual(result["schema"], "tempest.meteoalarm-areas/1")
        self.assertEqual(result["source"], "MeteoAlarm Geocodes")
        self.assertEqual([area[0] for area in result["areas"]], ["AT101", "DE407"])
        self.assertEqual(result["areas"][1][2], "Lippe")
        self.assertEqual(result["areas"][0][1], "AT")

    def test_build_areas_rejects_a_document_without_features(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "bad.json"
            source.write_text(json.dumps({"type": "FeatureCollection"}), encoding="utf-8")
            with self.assertRaises(ValueError):
                self.tool.build_areas(str(source), 0.004, 3)

    def test_main_returns_an_error_for_a_missing_source(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp) / "areas.json"
            code = self.tool.main(["--source", str(Path(tmp) / "missing.json"), "--output", str(output)])
        self.assertEqual(code, 1)
        self.assertFalse(output.exists())

    # FB Changed (20261231): added this test. It checks that the enabled
    # MeteoAlarm source has valid country slugs, unique slugs, and that every
    # slug country is covered by the bundled area polygons or the coarse
    # polygon-feed bounds. This test is new.
    def test_alerts_config_covers_every_meteoalarm_country(self) -> None:
        config = json.loads(
            (ROOT / "config" / "sources" / "alerts.json").read_text(
                encoding="utf-8"
            )
        )
        sources = [
            source
            for source in config.get("sources", [])
            if source.get("adapter") == "meteoalarm"
        ]
        self.assertEqual(len(sources), 1)
        source = sources[0]
        self.assertTrue(source.get("enabled"))
        options = source.get("options", {})
        slugs = options.get("feedSlugs", {})
        bounds = options.get("polygonCountryBounds", {})
        self.assertGreaterEqual(len(slugs), 35)
        for code, slug in slugs.items():
            self.assertRegex(code, r"^[A-Z]{2}$")
            self.assertRegex(slug, r"^[a-z][a-z-]{1,40}$")
            self.assertNotIn("--", slug)
            self.assertFalse(slug.endswith("-"))
        self.assertEqual(len(set(slugs.values())), len(slugs))
        for code in bounds:
            self.assertIn(code, slugs)
            box = bounds[code]
            self.assertEqual(len(box), 4)
            self.assertLess(box[0], box[2])
            self.assertLess(box[1], box[3])
        asset = json.loads(
            (ROOT / "assets" / "map" / "meteoalarm_areas.json").read_text(
                encoding="utf-8"
            )
        )
        area_countries = {area[1] for area in asset.get("areas", [])}
        covered = {
            code
            for code in slugs
            if code in area_countries or code in bounds
        }
        self.assertEqual(covered, set(slugs))

    def test_the_bundled_asset_has_the_expected_shape(self) -> None:
        asset = ROOT / "assets" / "map" / "meteoalarm_areas.json"
        self.assertTrue(asset.is_file(), "assets/map/meteoalarm_areas.json is missing.")
        document = json.loads(asset.read_text(encoding="utf-8"))
        self.assertEqual(document.get("schema"), "tempest.meteoalarm-areas/1")
        areas = document.get("areas")
        self.assertIsInstance(areas, list)
        self.assertGreater(len(areas), 1000)
        countries = set()
        for area in areas:
            self.assertEqual(len(area), 4, "Each area has code, country, name and polygons.")
            self.assertTrue(area[0])
            self.assertEqual(len(area[1]), 2)
            countries.add(area[1])
            self.assertTrue(area[3])
            for polygon in area[3]:
                self.assertTrue(polygon)
                for ring in polygon:
                    self.assertGreaterEqual(len(ring), 3)
                    for point in ring:
                        self.assertEqual(len(point), 2)
                        self.assertGreaterEqual(point[0], -90)
                        self.assertLessEqual(point[0], 90)
                        self.assertGreaterEqual(point[1], -180)
                        self.assertLessEqual(point[1], 180)
        self.assertGreaterEqual(len(countries), 20)


if __name__ == "__main__":
    unittest.main()
