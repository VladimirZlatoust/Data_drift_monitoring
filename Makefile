.PHONY: install train pipeline evaluate monitor down lint format typecheck test presentation presentation-hitech clean

PY := poetry run

install:
	poetry install

train:
	$(PY) drift-train

pipeline:
	$(PY) drift-pipeline

evaluate:
	$(PY) drift-evaluate

monitor:
	docker compose up --build -d

down:
	docker compose down

lint:
	$(PY) ruff check src tests

format:
	$(PY) ruff format src tests

typecheck:
	$(PY) mypy src/driftmonitor

test:
	$(PY) pytest

presentation:
	$(PY) python -m driftmonitor.presentation

presentation-hitech:
	$(PY) python scripts/build_hitech_presentation.py

clean:
	rm -rf data models artifacts reports catboost_info
