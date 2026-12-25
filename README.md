# startup_atlas_fr

An atlas of French start-ups and scale-ups, built from public funding rounds.

The map shows one dot per company, grouped by city. Search a company by name, or filter by sector, region, amount raised or investors, then open a city to list its companies, each linked to its Tech.eu page.

Companies and rounds that the source records twice are merged, each with its proof in `seeds/`. A company that changed both its name and its website can still appear twice.

Two filters were left out on purpose: founding year is known for only 49% of the companies on the map, and 46% have "Other" as their latest funding stage.

## Data source

Funding rounds and exits come from the [Tech.eu Funding Explorer](https://funding.tech.eu) public API, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Every figure shown by this project cites the source. Cities are matched to the French communes of the [API Découpage administratif](https://geo.api.gouv.fr) (Licence Ouverte 2.0) and placed with points computed from IGN Admin Express 2018 contours, through [france-geojson](https://github.com/gregoiredavid/france-geojson) (Licence Ouverte). Legal units (SIREN, creation date, headcount band, head office) come from SIRENE through the [API Recherche d'entreprises](https://recherche-entreprises.api.gouv.fr); company officers are never kept. Raw data is not stored in this repository. Licences and credits: [SOURCES.md](SOURCES.md).

## Stack

- Python (standard library) for collection: timestamped raw dumps.
- dbt with DuckDB for staging and marts; all filtering happens in the model, none at collection time.
- A static web page for the map: one HTML file, no library.

## How to run

You need Python 3.10 or later and `make`. Install dbt, DuckDB and Jupyter in a virtual environment first:

```sh
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

Collect the raw data:

```sh
make collect
```

This writes `data/raw/<date>/` with `rounds.jsonl`, `exits.jsonl` and `manifest.json` (calls, row counts, timestamps), plus `communes.json`, `commune_points.json` and `department_contours.geojson` with their manifests. An existing dump is never overwritten. Optionally, list expected company names in `config/witnesses.txt` (one per line, not tracked) to check they are present.

Build the dbt models. The first build leaves out the SIRENE models, whose data is not collected yet; the DuckDB profile in the repository root writes to `data/warehouse.duckdb`:

```sh
make debug
make build EXCLUDE="source:sirene+"
```

Export the marts as JSON (written to `export/`, not tracked), then build the map (written to `site/index.html`, not tracked):

```sh
make export
make map
```

Optionally, match the companies to SIRENE legal units. The search reads the companies of the first build and takes about 25 minutes; the map does not use its result yet:

```sh
make sirene
make build
```

Read the data profile, which documents coverage, quality and the rules handed to dbt:

```sh
.venv/bin/jupyter lab notebooks/01_data_profile.ipynb
```

Explore a dump in the browser with the [DuckDB command line](https://duckdb.org), `duckdb -ui`, for example:

```sql
SELECT date, company.name, company.city, stage, amountEur
FROM read_json_auto('data/raw/<date>/rounds.jsonl')
ORDER BY date DESC;
```
