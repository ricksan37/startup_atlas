# startup_atlas_fr

An atlas of French start-ups and scale-ups, built from public funding rounds.

The goal is a visual cockpit of the ecosystem: filter companies by sector, region, founding year, stage, amount raised or investor, and open a company to see its funding history. Later layers will add headcount, open positions and tech stack.

## Data source

Funding rounds and exits come from the [Tech.eu Funding Explorer](https://funding.tech.eu) public API, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Every figure shown by this project cites the source. Raw data is not stored in this repository.

## Stack

- Python (standard library) for collection: timestamped raw dumps.
- dbt with DuckDB for staging and marts; all filtering happens in the model, none at collection time.
- A static web page for the cockpit.

## How to run

Commands will be documented as each step lands.
