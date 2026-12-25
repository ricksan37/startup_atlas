"""Collect one point per French commune, computed from open IGN contours.

The points of geo.api.gouv.fr derive from ODbL contours, whose share-alike
clause would follow them into the published map. The contours read here are IGN
Admin Express data under the Licence Ouverte, republished as GeoJSON. Writes
data/raw/<date>/commune_points.json and its manifest; contours are not kept.
Run with `make collect`, or python3 extract/fetch_commune_points.py.
"""

import json
import sys
import urllib.request
from datetime import date, datetime, timezone
from pathlib import Path

# A fixed commit: the same contours, so the same points, at every collection.
COMMIT = "5d34ee6d0140c29f785fdb047d9329f1aab58833"
URL = (
    "https://raw.githubusercontent.com/gregoiredavid/france-geojson/"
    f"{COMMIT}/communes-avec-outre-mer.geojson"
)
USER_AGENT = "startup_atlas_fr/0.1"
ROOT = Path(__file__).resolve().parent.parent


def ring_centroid(ring: list) -> tuple[float, float, float]:
    """Return the area of a closed ring and its centroid (longitude, latitude)."""
    # Relative to the first vertex: a commune is tiny next to its coordinates,
    # and the products would lose precision.
    origin_x, origin_y = ring[0][:2]
    area = x_sum = y_sum = 0.0
    for start, end in zip(ring, ring[1:]):
        x1, y1 = start[0] - origin_x, start[1] - origin_y
        x2, y2 = end[0] - origin_x, end[1] - origin_y
        cross = x1 * y2 - x2 * y1
        area += cross / 2
        x_sum += (x1 + x2) * cross
        y_sum += (y1 + y2) * cross
    if area == 0:
        return 0.0, origin_x, origin_y
    return abs(area), origin_x + x_sum / (6 * area), origin_y + y_sum / (6 * area)


def commune_point(geometry: dict) -> tuple[float, float]:
    """Return the centroid of the largest part, so islands do not pull it out to sea."""
    polygons = geometry["coordinates"]
    if geometry["type"] == "Polygon":
        polygons = [polygons]
    _, longitude, latitude = max(ring_centroid(polygon[0]) for polygon in polygons)
    return longitude, latitude


def main() -> int:
    out_dir = ROOT / "data" / "raw" / date.today().isoformat()
    out_file = out_dir / "commune_points.json"
    if out_file.exists():
        print(f"{out_file} already exists: a dump is never overwritten.")
        return 1

    started_at = datetime.now(timezone.utc).isoformat()
    request = urllib.request.Request(URL, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        features = json.load(response)["features"]

    points = []
    for feature in features:
        longitude, latitude = commune_point(feature["geometry"])
        points.append({
            "code": feature["properties"]["code"],
            # Four decimals, about 10 m: enough to place a city on a map.
            "longitude": round(longitude, 4),
            "latitude": round(latitude, 4),
        })

    out_dir.mkdir(parents=True, exist_ok=True)
    out_file.write_text(json.dumps(points), encoding="utf-8")
    manifest = {
        "source": "IGN Admin Express COG 2018, through gregoiredavid/france-geojson",
        "license": "Licence Ouverte",
        "url": URL,
        "started_at": started_at,
        "rows": len(points),
    }
    (out_dir / "commune_points_manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"dump: {out_file}")
    print(f"commune points: {len(points)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
