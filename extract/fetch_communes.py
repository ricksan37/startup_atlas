"""Collect every French commune from the geo.api.gouv.fr API (Etalab open licence).

Writes one raw dump per day under data/raw/<date>/communes.json so that dbt
can match the cities named in funding rounds. One call returns the whole list.
Points are left out on purpose: they derive from ODbL contours (see
fetch_commune_points.py).
"""

import json
import sys
import urllib.request
from datetime import date, datetime, timezone
from pathlib import Path

URL = (
    "https://geo.api.gouv.fr/communes"
    "?fields=nom,code,codeDepartement,departement,codeRegion,region,population"
    "&format=json"
)
USER_AGENT = "startup_atlas_fr/0.1"
ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    out_dir = ROOT / "data" / "raw" / date.today().isoformat()
    out_file = out_dir / "communes.json"
    if out_file.exists():
        print(f"{out_file} already exists: a dump is never overwritten.")
        return 1

    started_at = datetime.now(timezone.utc).isoformat()
    request = urllib.request.Request(URL, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        communes = json.load(response)

    out_dir.mkdir(parents=True, exist_ok=True)
    out_file.write_text(json.dumps(communes, ensure_ascii=False), encoding="utf-8")
    manifest = {
        "source": "geo.api.gouv.fr (API Découpage administratif)",
        "license": "Licence Ouverte Etalab 2.0",
        "url": URL,
        "started_at": started_at,
        "rows": len(communes),
    }
    (out_dir / "communes_manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"dump: {out_file}")
    print(f"communes: {len(communes)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
