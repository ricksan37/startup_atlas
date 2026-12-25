"""Search every company of the atlas in SIRENE, through the API Recherche d'entreprises.

For each company of int_companies_joined, ask for its name within its department,
then, when nothing comes back, without the department (head offices are often
registered elsewhere). Candidates are written raw to data/raw/<date>/
sirene_search.jsonl; choosing the right one is dbt's job, so the rule stays
testable. Company officers ("dirigeants") are never kept: they name people.
Run after `make build SELECT="+int_companies_joined"`, with `make sirene`. Resumes where it stopped.
"""

import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import date
from pathlib import Path

import duckdb

API = "https://recherche-entreprises.api.gouv.fr/search"
USER_AGENT = "startup_atlas_fr/0.1"
# The API allows 7 calls per second; 0.2 s keeps us at 5.
PAUSE_SECONDS = 0.2
# Five candidates keep the dump small; how often the right legal unit ranks
# lower has not been measured.
CANDIDATES = 5
ROOT = Path(__file__).resolve().parent.parent

COMPANY_FIELDS = [
    "siren", "nom_raison_sociale", "nom_complet", "sigle", "date_creation",
    "tranche_effectif_salarie", "annee_tranche_effectif_salarie", "etat_administratif",
    "date_fermeture", "activite_principale", "nature_juridique", "categorie_entreprise",
]
HEAD_OFFICE_FIELDS = [
    "siret", "adresse", "code_postal", "commune", "libelle_commune", "departement",
    "latitude", "longitude", "nom_commercial", "liste_enseignes", "etat_administratif",
]


def search(name: str, department: str | None) -> list:
    """Return up to CANDIDATES trimmed results, retrying on rate limits."""
    params = {"q": name, "per_page": CANDIDATES}
    if department:
        params["departement"] = department
    url = f"{API}?{urllib.parse.urlencode(params)}"
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for attempt in range(5):
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                results = json.load(response).get("results", [])
            break
        except urllib.error.HTTPError as error:
            if error.code != 429:
                raise
            time.sleep(2 ** attempt)
    else:
        raise RuntimeError(f"still rate-limited: {name}")
    trimmed = []
    for r in results:
        item = {k: r.get(k) for k in COMPANY_FIELDS}
        item["siege"] = {k: (r.get("siege") or {}).get(k) for k in HEAD_OFFICE_FIELDS}
        trimmed.append(item)
    return trimmed


def main() -> int:
    warehouse = ROOT / "data" / "warehouse.duckdb"
    con = duckdb.connect(str(warehouse), read_only=True)
    companies = con.execute(
        "select cast(company_id as varchar), company_name, department_code "
        "from int_companies_joined where coalesce(city_is_foreign, false) = false"
    ).fetchall()
    con.close()

    out_file = ROOT / "data" / "raw" / date.today().isoformat() / "sirene_search.jsonl"
    out_file.parent.mkdir(parents=True, exist_ok=True)
    done = set()
    if out_file.exists():
        done = {json.loads(line)["company_id"] for line in out_file.open(encoding="utf-8")}

    with out_file.open("a", encoding="utf-8") as handle:
        for i, (company_id, name, department) in enumerate(companies, 1):
            if company_id in done:
                continue
            results, scope = [], None
            if department:
                results, scope = search(name, department), "department"
                time.sleep(PAUSE_SECONDS)
            if not results:
                results, scope = search(name, None), "national"
                time.sleep(PAUSE_SECONDS)
            record = {"company_id": company_id, "company_name": name,
                      "department_code": department, "search_scope": scope,
                      "candidates": results}
            handle.write(json.dumps(record, ensure_ascii=False) + "\n")
            handle.flush()
            if i % 250 == 0:
                print(f"{i}/{len(companies)}", flush=True)

    total = sum(1 for _ in out_file.open(encoding="utf-8"))
    print(f"done: {total} companies searched, {out_file}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
