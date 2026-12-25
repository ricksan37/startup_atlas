# startup_atlas_fr

An atlas of French start-ups and scale-ups, built from public funding rounds.

The goal is a visual cockpit of the ecosystem: filter companies by sector, region, founding year, stage, amount raised or investor, and open a company to see its funding history. Later layers will add headcount, open positions and tech stack.

## Data source

Funding rounds and exits come from the [Tech.eu Funding Explorer](https://funding.tech.eu) public API, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Every figure shown by this project cites the source. Cities are matched to the French communes of the [API Découpage administratif](https://geo.api.gouv.fr) (Licence Ouverte 2.0) and placed with points computed from IGN Admin Express 2018 contours, through [france-geojson](https://github.com/gregoiredavid/france-geojson) (Licence Ouverte). Legal units (SIREN, creation date, headcount band, head office) come from SIRENE through the [API Recherche d'entreprises](https://recherche-entreprises.api.gouv.fr); company officers are never kept. Raw data is not stored in this repository. Licences and credits: [SOURCES.md](SOURCES.md).

## Stack

- Python (standard library) for collection: timestamped raw dumps.
- dbt with DuckDB for staging and marts; all filtering happens in the model, none at collection time.
- A static web page for the cockpit.

## How to run

Collect the raw data (Python 3, no dependency):

```sh
make collect
```

This writes `data/raw/<date>/` with `rounds.jsonl`, `exits.jsonl` and `manifest.json` (calls, row counts, timestamps), plus `communes.json` and `commune_points.json` with their manifests. An existing dump is never overwritten. Optionally, list expected company names in `config/witnesses.txt` (one per line, not tracked) to check they are present.

Build the dbt models (dbt 2 with its built-in DuckDB adapter; the DuckDB profile in the repository root writes to `data/warehouse.duckdb`):

```sh
make debug
make build
```

Export the marts as JSON for the cockpit page (written to `export/`, not tracked):

```sh
make export
```

Read the data profile, which documents coverage, quality and the rules handed to dbt:

```sh
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/jupyter lab notebooks/01_data_profile.ipynb
```

Explore a dump in the browser with `duckdb -ui`, for example:

```sql
SELECT date, company.name, company.city, stage, amountEur
FROM read_json_auto('data/raw/<date>/rounds.jsonl')
ORDER BY date DESC;
```
