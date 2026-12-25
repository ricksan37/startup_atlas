"""Export the dbt marts as JSON files for the map page.

The map is a static page with no database: scripts/build_map.py writes the data
it needs into the page from these files. Each table is written column-wise ({"columns": [...], "rows": [[...]]})
because repeating every key on every row would roughly double the size.
Run after `make build`, with `make export`; files land in export/, which Git ignores.
"""

import json
import sys
from datetime import date, datetime, timezone
from decimal import Decimal
from pathlib import Path
from uuid import UUID

import duckdb

ROOT = Path(__file__).resolve().parent.parent
WAREHOUSE = ROOT / "data" / "warehouse.duckdb"
OUT_DIR = ROOT / "export"
# The bridges' composite ids exist for dbt's uniqueness tests only; the page
# never reads them, and they would double the size of those two files.
QUERIES = {
    "companies": "select * from dim_companies",
    "rounds": "select * from fct_rounds",
    "investors": "select * from dim_investors",
    "round_investors": "select round_id, investor_key from bridge_round_investors",
    "company_sectors": "select company_id, sector from bridge_company_sectors",
}


def to_json_value(value):
    """Turn DuckDB result types into plain JSON values."""
    if isinstance(value, (date, datetime, UUID)):
        return str(value)
    if isinstance(value, Decimal):
        return float(value)
    # DuckDB hands a MAP back as {"key": [...], "value": [...]}.
    if isinstance(value, dict) and set(value) == {"key", "value"}:
        return dict(zip(value["key"], value["value"]))
    if isinstance(value, list):
        return [to_json_value(v) for v in value]
    return value


def export_query(con, sql: str) -> dict:
    """Run one query and return its column names and rows as JSON values."""
    cursor = con.execute(sql)
    columns = [d[0] for d in cursor.description]
    rows = [[to_json_value(v) for v in row] for row in cursor.fetchall()]
    return {"columns": columns, "rows": rows}


def latest_manifest() -> dict:
    """Read the funding manifest of the dump the marts were built from."""
    latest = max(p for p in (ROOT / "data" / "raw").iterdir() if (p / "manifest.json").exists())
    return json.loads((latest / "manifest.json").read_text())


def main() -> int:
    if not WAREHOUSE.exists():
        print(f"{WAREHOUSE} not found: run `make build` first.")
        return 1
    OUT_DIR.mkdir(exist_ok=True)
    con = duckdb.connect(str(WAREHOUSE), read_only=True)

    counts = {}
    for name, sql in QUERIES.items():
        payload = export_query(con, sql)
        path = OUT_DIR / f"{name}.json"
        path.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        counts[name] = len(payload["rows"])
        print(f"{name}: {counts[name]} rows, {path.stat().st_size / 1e6:.2f} MB")

    manifest = latest_manifest()
    meta = {
        "exported_at": datetime.now(timezone.utc).isoformat(),
        "funding_collected_at": manifest["started_at"],
        "rows": counts,
        "sources": [
            {"name": "Tech.eu Funding Explorer", "url": "https://funding.tech.eu", "license": "CC BY 4.0"},
            {"name": "API Découpage administratif", "url": "https://geo.api.gouv.fr",
             "license": "Licence Ouverte 2.0"},
            {"name": "IGN Admin Express COG 2018, through france-geojson",
             "url": "https://github.com/gregoiredavid/france-geojson", "license": "Licence Ouverte"},
        ],
    }
    (OUT_DIR / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    total = sum(p.stat().st_size for p in OUT_DIR.glob("*.json")) / 1e6
    print(f"total: {total:.2f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
