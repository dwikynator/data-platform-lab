# Data Platform Lab — Engineering Rules (`AGENTS.md`)

> **Public repo rules.** Keep this file under 200 lines. Never add local machine paths, secrets, or verbatim paid course/book text here. Machine-local reference paths belong in gitignored `AGENTS.local.md`.

## 1. Stack & Versions
- **Python:** 3.12 (`requires-python = ">=3.11,<3.13"`), managed with `uv` (`uv.lock` pinned). Package name: `src/data_platform/` (never `platform/`).
- **Local Infra (`ENV=local`):** Profile-gated Docker Compose (`core-storage`, `cdc-stream`, `inspect-ui`, `orchestration`, plus optional `streaming-flink` in Phase 3). Designed for 16GB RAM (Apple Silicon ARM64).
- **Storage & Catalog:** Apache Iceberg on MinIO + REST Catalog backed by **persistent SQLite** (`jdbc:sqlite:file:/var/lib/iceberg/catalog.db` on a Docker volume, never `:memory:`). In AWS (`ENV=aws`): S3 + AWS Glue Data Catalog.
- **OLTP & Governance:** Postgres 16 (`wal_level=logical`). Schemas: `olist` (8 tables, no `geolocation`) and `governance` (`ingest_watermarks`, `pii_vault`).
- **Streaming & CDC:** Kafka (KRaft, single broker, no ZooKeeper) + Debezium Connect (keep **raw envelope**: `op`, `ts_ms`, `before`, `after`).
- **Transform:** `dbt Core` + `dbt-duckdb` in Phase 1 (reads Bronze Iceberg, writes Silver/Gold to local DuckDB file). `dbt-snowflake` in Phase 2.
- **Orchestration:** `airflow standalone` (1 container + Postgres metadata) locally; 3 thin domain DAGs (`commerce`, `clickstream`, `reference`) + 1 dbt DAG triggered via Airflow Datasets.
- **Heavy Compute / Cloud (Phase 2+):** Terraform split into `infra/foundation/` (long-lived) and `infra/ephemeral/` (`mode=lean` or `mode=managed`), EMR Serverless Spark (REES46 5–15 GB), Snowflake (`X-SMALL`, `AUTO_SUSPEND=60`).
- **Phase 3–4:** Apache Flink (stateful sessionization), `pgvector` inside Postgres + local `sentence-transformers` embeddings (swappable LLM adapter), Reverse ETL.

## 2. Working Mode (Owner Drives, Block by Block)
- **Scope strictly to the current block.** Never scaffold future blocks or dump unrequested boilerplate.
- **Interview-Prep Strict task split:**
  - *AI leads (owner reviews):* Docker Compose, Terraform stanzas, CI YAML, DAG skeletons, dbt scaffolds, test scaffolding, docs/descriptions.
  - *Owner writes first pass (AI assists):* core DE logic (dbt models, CDC consumer, watermark extractor, `pii_vault`, `gdpr_forget`, PII scrubber, Flink windowing, Reverse ETL diff/upsert), complex SQL, modeling, and ADRs. When asked to stub a block, leave core logic as clear `TODO`s.
  - *AI stays out:* Never run `terraform apply`, `terraform destroy`, IAM policy changes, `DELETE`/`UPDATE` without the owner's explicit `WHERE`, PII/GDPR execution, or final data-contract approvals.
- **Debugging:** When given an error log, return ranked root-cause hypotheses and verification commands first. Do **not** auto-apply fixes until the owner confirms.
- **Communication:** Use plain English and short sentences.

## 3. Conventions
- **SQL / dbt:**
  - Use CTE chains, never nested subqueries. One CTE per logical step.
  - `snake_case` everywhere. Tables plural, columns singular.
  - Timestamps end in `_at` (UTC); dates end in `_date`.
  - Handle `NULL` explicitly (`IS NULL`, `IS NOT NULL`, `COALESCE`). Never assume `!=` keeps `NULL`s.
  - Layers: `staging/` (views, 1:1 with source), `intermediate/` (ephemeral/view, anti-fan-out aggregations), `snapshots/` (SCD2), `marts/` (table or incremental `merge`).
  - Every fact and mart requires `unique` + `not_null` tests on its PK and column descriptions.
- **Python:**
  - Type hints and concise docstrings required on all functions.
  - Use `pydantic` v2 for schema validation and `structlog` (JSON) for logging.
  - Keep ingestion scripts YAML-driven via `domains/<domain>/ingest.yaml` (no hardcoded table lists).
  - Always commit Kafka offsets or `governance.ingest_watermarks` **only after** the Iceberg write commits.
  - Tokenize `customers` PII **at ingestion, before writing Bronze Iceberg**.
- **Templates:** Extend `airflow/dags/templates/dag_template.py` and `src/data_platform/spark_session.py` once created.

## 4. Never Do This
- Never write `SELECT *` in production dbt marts.
- Never join `commerce` (Olist) and `clickstream` (REES46) on user or product IDs (separate datasets/domains).
- Never use `customer_id` as a unique person key in Olist; use `customer_unique_id`.
- Never join `orders` directly to `order_items` or `order_payments` before aggregating to 1 row per `order_id`.
- Never write plaintext customer PII to Iceberg, logs, or vector chunks.
- Never use Python UDFs in Spark when a native function exists.
- Never call `.collect()` on a Spark DataFrame without checking row count first.
- Never commit secrets, `.env`, `AGENTS.local.md`, raw Kaggle data (`data/`), or local DuckDB files.
- Never paste verbatim text from paid courses or books.

## 5. Schema & Docs Pointers
- `docs/schema.md` — table grains, PK/FKs, nullability, and business rules.
- `docs/architecture.md` — end-to-end flow and ingestion contracts.
- `docs/data-contracts/` and `domains/*/data_product.yaml` — domain contracts.
- `docs/adr/` — Architecture Decision Records.
- `dbt/target/manifest.json` — full compiled dbt DAG (after `dbt parse`).

## 6. Verification Gate (Before Finishing a Block)
Before marking any block done, remind the owner to verify:
1. Automated checks: `uv run ruff check .`, `uv run pytest`, and (if dbt changed) `dbt build`.
2. **Idempotency:** run the ingestion/pipeline twice and confirm identical state.
3. **SQL / dbt:** count rows before/after every `JOIN`, check `NULL`s, inspect `LIMIT 100`, run `COUNT(*)` vs `COUNT(DISTINCT pk)`, and check `EXPLAIN`.
4. **Git hygiene:** confirm `git status` is clean of secrets, `data/`, and `AGENTS.local.md`.
