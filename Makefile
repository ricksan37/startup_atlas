# Common commands. dbt reads its DuckDB profile from the repository root.
DBT := .venv/bin/dbt --profiles-dir .

# dbt 2 runs unit tests locally on DuckDB only behind this experimental flag.
export DBT_ENGINE_EXPERIMENTAL_LOCAL_UNIT_TESTS := true

.PHONY: collect debug build

collect:
	python3 extract/fetch_funding.py

debug:
	$(DBT) debug

build:
	$(DBT) build
