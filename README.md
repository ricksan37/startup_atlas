# Startup Atlas

An atlas of French start-ups and scale-ups, built from public funding rounds.

**[Open the map](https://ricksan37.github.io/startup_atlas/)** (in French)

The map shows one dot per company, grouped by city. Search a company by name, or filter by sector, region, amount raised or investors, then open a city to list its companies, each linked to its Tech.eu page.

Under the map, a timeline shows the amounts raised each year since 2010. It follows the same filters, and a click on a year keeps only the companies funded that year. Debt is drawn apart, because a single loan can change the picture: 4.4 of the 10.8 billion euros of 2024 are one loan to a battery maker.

Companies and rounds that the source records twice are merged, each with its proof in `seeds/`. A company that changed both its name and its website can still appear twice.

The funding stage is left out of the filters on purpose: 46% of the companies have "Other" as their latest one.

The founding year comes from two sources, because neither is safe alone: Tech.eu gives 2007 by default to many companies, and SIRENE is matched by name, so it can hold a namesake. A year is published when both agree or when only one is plausible, and left out when they contradict each other. It is known for 73% of the companies on the map, against 49% in Tech.eu.

## Data source

Funding rounds and exits come from the [Tech.eu Funding Explorer](https://funding.tech.eu) public API, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Every figure shown by this project cites the source. Cities are matched to the French communes of the [API Découpage administratif](https://geo.api.gouv.fr) (Licence Ouverte 2.0) and placed with points computed from IGN Admin Express 2018 contours, through [france-geojson](https://github.com/gregoiredavid/france-geojson) (Licence Ouverte). Legal units (SIREN, creation date, headcount band, head office) come from SIRENE through the [API Recherche d'entreprises](https://recherche-entreprises.api.gouv.fr); company officers are never kept. Raw data is not stored in this repository. Licences and credits: [SOURCES.md](SOURCES.md).

## Stack

- Python (standard library) for collection: timestamped raw dumps.
- dbt with DuckDB for the model, its tests and its documentation; all filtering happens there, none at collection time.
- A static web page for the map: one HTML file, no library.

## Data model

```mermaid
flowchart LR
    F[Tech.eu rounds and exits] --> SF[staging: funding]
    G[Communes and points] --> SG[staging: geo]
    S[SIRENE search] --> SS[staging: sirene]
    SF --> D[Rounds and exits without duplicates]
    SF --> C[Cities placed on a commune]
    SG --> C
    D --> J[Companies, one row each]
    C --> J
    D --> I[Investors, spellings merged]
    J --> M[Marts]
    D --> M
    I --> M
    SS --> L[SIRENE matching]
    J --> L
    L --> Y[Founding year, both sources compared]
    J --> Y
    Y --> M
    M --> P[Map]
```

| Mart | One row per |
|---|---|
| `dim_companies` | company, with its place, funding summary and latest exit |
| `fct_rounds` | funding round |
| `dim_investors` | investor |
| `bridge_round_investors` | round and investor |
| `bridge_company_sectors` | company and sector |
| `dim_day` | day, the calendar of the semantic layer |

The marts file also defines five metrics with the dbt Semantic Layer syntax: rounds, funded companies, amount raised, debt raised and median round. Debt has its own metric and is left out of the other amounts, the same choice as on the map. The metrics cover every funded company, the map only the ones it can place, so its totals are slightly lower.

Every column of the marts is documented in `models/marts/_marts__models.yml`. Manual decisions (merged companies and investors, corrected cities) live in `seeds/`, never in the SQL. Unit tests cover the rules that decide something: where the rounds of a merged company go, which commune a city means, which legal unit matches, which founding year to trust. Two warnings flag companies that may have been recorded twice in a new collection.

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

Build the list of companies, then search each one in SIRENE (about 25 minutes, resumes if stopped), then build everything. The DuckDB profile in the repository root writes to `data/warehouse.duckdb`:

```sh
make debug
make build SELECT="+int_companies_joined"
make sirene
make build
```

Export the marts as JSON (written to `export/`, not tracked), then build the map (written to `site/index.html`, not tracked):

```sh
make export
make map
```

The map online is the copy in `docs/`, served by GitHub Pages. Once the new page is checked, `make publish` replaces that copy; the next push puts it online.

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

## What you can reuse

- [Text macros](macros/text_cleaning.sql): dbt macros for DuckDB that repair the broken accents found in the source, and compare city or company names.
- [SIRENE matching](models/intermediate/int_companies_sirene_matched.sql): the name must match first, then three tie-breaks apply. Doubtful cases are flagged for review.

## Licence

The code is under the [MIT licence](LICENSE). The data shown on the map keeps the licences of its sources ([SOURCES.md](SOURCES.md)).
