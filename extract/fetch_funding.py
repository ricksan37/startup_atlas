"""Collect French funding rounds and exits from the Tech.eu Funding Explorer API.

Writes one raw, untransformed dump per day under data/raw/<date>/ so that
dbt owns every filter and every cleaning rule. Data is CC BY 4.0: any figure
derived from it must cite "Tech.eu Funding Explorer".
Run with `make collect`, or python3 extract/fetch_funding.py.
"""

import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, timezone
from pathlib import Path

BASE_URL = "https://funding.tech.eu/api/v1"
PAGE_SIZE = 100  # API maximum.
# 120 calls per minute is the API limit; 0.6 s keeps us at about 100.
PAUSE_SECONDS = 0.6
# Guard against a cursor loop: a full French pull needs about 64 calls,
# far below the 2,000 calls per day the API allows.
MAX_CALLS = 300
USER_AGENT = "startup_atlas_fr/0.1"

ROOT = Path(__file__).resolve().parent.parent
# Names expected in the dump, to check that it is complete. Local, not tracked.
WITNESSES_FILE = ROOT / "config" / "witnesses.txt"


def load_witnesses() -> list:
    """Return the witness company names, or an empty list if the file is absent."""
    if not WITNESSES_FILE.exists():
        return []
    lines = WITNESSES_FILE.read_text(encoding="utf-8").splitlines()
    return [line.strip() for line in lines if line.strip()]


def get_json(url: str) -> dict:
    """Fetch one URL, waiting and retrying when the API rate-limits us."""
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for _ in range(5):
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            if error.code != 429:
                raise
            wait = int(error.headers.get("retry-after", "60"))
            print(f"  rate-limited, waiting {wait} s")
            time.sleep(wait)
    raise RuntimeError(f"still rate-limited after 5 attempts: {url}")


def fetch_all(endpoint: str, params: dict, calls: list) -> list:
    """Follow nextCursor until the endpoint has no more pages."""
    records = []
    cursor = None
    while True:
        if len(calls) >= MAX_CALLS:
            raise RuntimeError(f"call cap of {MAX_CALLS} reached on {endpoint}")
        query = {**params, "limit": PAGE_SIZE}
        if cursor:
            query["after"] = cursor
        url = f"{BASE_URL}/{endpoint}?{urllib.parse.urlencode(query)}"
        page = get_json(url)
        calls.append(url)
        records.extend(page.get("data", []))
        cursor = page.get("nextCursor")
        if not cursor:
            return records
        time.sleep(PAUSE_SECONDS)


def write_jsonl(path: Path, records: list) -> None:
    with path.open("w", encoding="utf-8") as handle:
        for record in records:
            handle.write(json.dumps(record, ensure_ascii=False) + "\n")


def main() -> int:
    out_dir = ROOT / "data" / "raw" / date.today().isoformat()
    # The folder alone proves nothing: the other scripts write to it too.
    if (out_dir / "rounds.jsonl").exists():
        print(f"{out_dir} already holds a funding dump: a dump is never overwritten.")
        return 1

    started_at = datetime.now(timezone.utc).isoformat()
    calls: list = []
    rounds = fetch_all("rounds", {"country": "France"}, calls)
    exits = fetch_all("exits", {"country": "France"}, calls)
    finished_at = datetime.now(timezone.utc).isoformat()

    out_dir.mkdir(parents=True, exist_ok=True)
    write_jsonl(out_dir / "rounds.jsonl", rounds)
    write_jsonl(out_dir / "exits.jsonl", exits)

    companies = {r["company"]["id"]: r["company"]["name"]
                 for r in rounds if r.get("company")}
    names = {name.casefold() for name in companies.values()}
    witnesses = load_witnesses()
    missing = [w for w in witnesses if w.casefold() not in names]

    manifest = {
        "source": "Tech.eu Funding Explorer",
        "license": "CC BY 4.0",
        "base_url": BASE_URL,
        "started_at": started_at,
        "finished_at": finished_at,
        "calls": len(calls),
        "rows": {"rounds": len(rounds), "exits": len(exits)},
        "distinct_companies": len(companies),
        "witnesses_missing": missing,
        "urls": calls,
    }
    (out_dir / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")

    print(f"dump: {out_dir}")
    print(f"calls: {len(calls)}")
    print(f"rounds: {len(rounds)}")
    print(f"exits: {len(exits)}")
    print(f"distinct companies: {len(companies)}")
    if witnesses:
        print(f"witnesses: {len(witnesses) - len(missing)}/{len(witnesses)}"
              + (f", missing: {', '.join(missing)}" if missing else ""))
    else:
        print(f"witnesses: skipped, {WITNESSES_FILE} not found")
    return 0


if __name__ == "__main__":
    sys.exit(main())
