# Common commands. dbt reads its DuckDB profile from the repository root.
DBT := .venv/bin/dbt --profiles-dir .

# dbt 2 runs unit tests locally on DuckDB only behind this experimental flag.
export DBT_ENGINE_EXPERIMENTAL_LOCAL_UNIT_TESTS := true

.PHONY: collect debug build export sirene

collect:
	python3 extract/fetch_funding.py
	python3 extract/fetch_communes.py
	python3 extract/fetch_commune_points.py

debug:
	$(DBT) debug

# Build one part of the project with `make build SELECT=staging`; without
# SELECT the whole project is built. A selector that matches nothing fails.
build:
	$(DBT) build $(if $(SELECT),--select $(SELECT)) \
		--warn-error-options '{"error": ["NoNodesForSelectionCriteria"]}'

# JSON files for the cockpit page, read from the marts built by `make build`.
export:
	.venv/bin/python scripts/export_cockpit.py

# Search every company in SIRENE (about 25 minutes, resumes if stopped).
sirene:
	.venv/bin/python extract/fetch_sirene.py
