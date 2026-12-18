.PHONY: help sync lint format test check

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-10s %s\n", $$1, $$2}'

sync: ## Install dependencies with uv (Python 3.12)
	uv sync

lint: ## Run ruff linter and format check
	uv run ruff check .
	uv run ruff format --check .

format: ## Format code with ruff
	uv run ruff format .

test: ## Run pytest suite
	uv run pytest

check: lint ## Run lint and package import smoke check
	uv run python -c "import data_platform"
