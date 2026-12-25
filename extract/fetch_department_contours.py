"""Collect the simplified contours of the French departments, drawn by the map.

IGN Admin Express data under the Licence Ouverte, republished as GeoJSON by the
same repository as the commune points. Writes data/raw/<date>/
department_contours.geojson and its manifest.
Run with `make collect`, or python3 extract/fetch_department_contours.py.
"""

import json
import sys
import urllib.request
from datetime import date, datetime, timezone
from pathlib import Path

# The commit used by fetch_commune_points.py: points and contours must match.
COMMIT = "5d34ee6d0140c29f785fdb047d9329f1aab58833"
URL = (
    "https://raw.githubusercontent.com/gregoiredavid/france-geojson/"
    f"{COMMIT}/departements-version-simplifiee.geojson"
)
USER_AGENT = "startup_atlas_fr/0.1"
ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    out_dir = ROOT / "data" / "raw" / date.today().isoformat()
    out_file = out_dir / "department_contours.geojson"
    if out_file.exists():
        print(f"{out_file} already exists: a dump is never overwritten.")
        return 1

    started_at = datetime.now(timezone.utc).isoformat()
    request = urllib.request.Request(URL, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        contours = json.load(response)

    out_dir.mkdir(parents=True, exist_ok=True)
    out_file.write_text(json.dumps(contours, ensure_ascii=False), encoding="utf-8")
    manifest = {
        "source": "IGN Admin Express COG 2018, through gregoiredavid/france-geojson",
        "license": "Licence Ouverte",
        "url": URL,
        "started_at": started_at,
        "rows": len(contours["features"]),
    }
    (out_dir / "department_contours_manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"dump: {out_file}")
    print(f"departments: {len(contours['features'])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
