---
name: oracle-vector-health-toolkit
description: >-
  Audits, scores, and refreshes vector embeddings in Oracle AI Database 23ai
  and 26ai using the VECTOR_HEALTH_TOOLKIT PL/SQL package and VHT_CONFIG
  metadata table. Validates vector dimensions, verifies vector index presence,
  calculates 0-100 table health scores, and safely batch-refreshes missing
  embeddings. Use when diagnosing Oracle Vector Search tables, checking RAG
  embedding integrity, installing or configuring VECTOR_HEALTH_TOOLKIT, or
  regenerating NULL vectors in Oracle 23ai/26ai. Monitors database and vector
  index health, not clinical or medical data.
license: MIT
compatibility: >-
  Requires user-provided access to Oracle AI Database 23ai or 26ai, SQLcl or
  SQL*Plus (or an equivalent Oracle SQL execution tool), CREATE TABLE and
  CREATE PROCEDURE privileges in the target vector schema, and an existing
  PL/SQL text-to-vector embedding function or in-database ONNX model.
metadata:
  author: "Malek Mohammed Al-Edresi"
  version: "1.0.0"
  database: "Oracle AI Database 23ai / 26ai"
  category: "Data & Databases"
---

# Oracle Vector Health Toolkit

Administer and monitor Oracle AI Database 23ai and 26ai AI Vector Search tables directly inside the database using the metadata-driven `VECTOR_HEALTH_TOOLKIT` PL/SQL package.

> **Scope clarification:** "Health" in this toolkit refers strictly to **Oracle database vector integrity and vector index health** (missing embeddings, dimension mismatches, vector format checks, and vector index presence), not clinical or medical records. Everything runs on the user's side against the user's own Oracle AI Database 23ai or 26ai instance.

## When to Use This Skill

Use this skill when the user asks to:

- Install or verify `VHT_CONFIG` and `VECTOR_HEALTH_TOOLKIT` in Oracle AI Database 23ai or 26ai.
- Discover vector columns and register application or RAG tables in `VHT_CONFIG`.
- Run a vector health audit (`check_system_health`) and interpret 0-100 scores, missing-embedding percentages, dimension mismatches, or missing vector indexes.
- Regenerate missing (`NULL`) vector embeddings in safe auto-committed batches (`refresh_missing_embeddings`).
- Run a pre-refresh source synchronization step (`sync_source_data`) or troubleshoot Oracle Vector Search administration errors.

Do **not** use this skill for non-Oracle vector databases, Oracle versions earlier than 23ai, or medical/clinical health workflows.

## Prerequisites

Before running any SQL against a database, confirm all of the following with the user:

1. **Oracle AI Database 23ai or 26ai access** (Free, Autonomous, or Enterprise). Native `VECTOR`, `VECTOR_DIMENSION_COUNT`, and `VECTOR_DIMENSION_FORMAT` functions are required.
2. **SQL execution tool** available in the user's environment (`sql` for Oracle SQLcl, `sqlplus` for Oracle SQL*Plus, or an existing database runner).
3. **Target schema privileges**: `CREATE TABLE`, `CREATE PROCEDURE`, `SELECT` and `UPDATE` on target vector tables, and `EXECUTE` on the configured embedding function.
4. **Target schema ownership**: Install in the **application schema that owns the vector tables**, not `SYS`, because the toolkit queries `USER_TABLES` and `USER_IND_COLUMNS`.
5. **Embedding function** (required for refresh operations): A PL/SQL function callable as `func_name(:text)` accepting `CLOB` (or implicitly convertible text) and returning a `VECTOR` with the expected dimensions.

## Guardrails and Safety Rules

- **Never hardcode credentials** in SQL files, scripts, or committed configs. Use interactive prompts, Oracle Wallet, or session environment variables supplied by the user.
- **Confirm before mutating**: Always confirm the target database service and schema before running DDL installation or DML refresh operations (`refresh_missing_embeddings`, `sync_source_data`).
- **Read before write**: Run read-only discovery and `check_system_health()` before running `refresh_missing_embeddings()`.
- **Validate dynamic SQL inputs**: `VECTOR_HEALTH_TOOLKIT` builds dynamic SQL from `VHT_CONFIG` columns and `sync_source_data(p_sync_statement)`. Always verify table names, column names, and callable PL/SQL objects against `USER_TAB_COLUMNS` and `USER_OBJECTS` before inserting into `VHT_CONFIG` or calling `sync_source_data`. Never pass untrusted user input directly to `sync_source_data`.

## Included Files

- `scripts/install_standalone.sql` — Self-contained single-file installer (creates `VHT_CONFIG`, compiles package spec and body, verifies `VALID` status). **Prefer this file when executing from a temporary path or isolated script runner.**
- `install.sql` — Modular installer for local SQLcl/SQL*Plus runs from the toolkit root directory (calls `@@vector_health_toolkit.pks` and `@@vector_health_toolkit.pkb`).
- `vector_health_toolkit.pks` — Package specification.
- `vector_health_toolkit.pkb` — Package body implementation.
- `config_example.sql` — Minimal sample `VHT_CONFIG` insert.
- `usage_examples.sql` — Minimal PL/SQL usage examples.
- `templates/vht_config_template.sql` — Ready-to-customize `VHT_CONFIG` templates (custom PL/SQL function, in-database ONNX `VECTOR_EMBEDDING` wrapper, and `DBMS_VECTOR.UTL_TO_EMBEDDING` wrapper).
- `templates/diagnostic_and_refresh.sql` — Pre-flight checks, safe full-CLOB health reporting, dry-run missing-vector counts, batch refresh, and optional sync templates.
- `references/architecture-and-scoring.md` — Detailed schema specification, PL/SQL API reference, exact 0-100 health score formula, vector index creation examples, and non-interactive SQLcl/SQL*Plus flags.
- `references/troubleshooting.md` — Diagnostics and fixes for common `ORA-*` errors, schema pitfalls, `@@` include failures, CLOB truncation, and package edge cases.

## Workflows

### 1. Pre-Flight Check and Installation

1. Verify Oracle version (`23` or `26`) and active schema using the pre-flight queries in `templates/diagnostic_and_refresh.sql`.
2. Confirm with the user that the connected user is the target vector schema (not `SYS`).
3. Run installation:
   - **Recommended (works from any directory or isolated temp file):**
     ```bash
     sql <username>@//<host>:<port>/<service_name> @scripts/install_standalone.sql
     ```
     (Or with SQL*Plus: `sqlplus <username>@//<host>:<port>/<service_name> @scripts/install_standalone.sql`.)
   - **Alternative (when current working directory is the toolkit root):**
     ```bash
     sql <username>@//<host>:<port>/<service_name> @install.sql
     ```
4. Verify installation succeeded: `VHT_CONFIG` exists in `USER_TABLES` and both `PACKAGE` and `PACKAGE BODY` for `VECTOR_HEALTH_TOOLKIT` report `STATUS = 'VALID'` in `USER_OBJECTS`.

### 2. Discover and Configure Vector Tables (`VHT_CONFIG`)

1. Inspect existing vector columns in the schema:
   ```sql
   SELECT table_name, column_name, data_type
   FROM user_tab_columns
   WHERE data_type = 'VECTOR'
   ORDER BY table_name, column_name;
   ```
2. For each table the user wants monitored, identify:
   - `table_name` (uppercase identifier in `USER_TABLES`)
   - `doc_id_column` (primary key or unique ID column)
   - `text_column` (source `CLOB` or `VARCHAR2` text column)
   - `vector_column` (`VECTOR` column)
   - `expected_dimensions` (integer matching the embedding model, e.g., `384`, `768`, `1024`, `1536`)
   - `embedding_function` (PL/SQL function taking text and returning `VECTOR`; see `templates/vht_config_template.sql` for ONNX `VECTOR_EMBEDDING` and `DBMS_VECTOR` wrappers)
3. Customize and run the `INSERT INTO vht_config ...; COMMIT;` template from `templates/vht_config_template.sql`.
4. Confirm active entries with `SELECT config_id, table_name, vector_column, expected_dimensions, embedding_function, is_active FROM vht_config ORDER BY config_id;`.

### 3. Run Vector Health Diagnostics

1. Execute `vector_health_toolkit.check_system_health()` (read-only). For schemas with many configured tables, prefer `SELECT vector_health_toolkit.check_system_health() FROM dual;` with `SET LONG 1000000` (see `templates/diagnostic_and_refresh.sql`) to avoid the 32,767-byte `DBMS_OUTPUT.PUT_LINE` buffer limit.
2. Parse the report per table and check exact scoring deductions in `references/architecture-and-scoring.md`:
   - `>= 90/100`: `HEALTHY`
   - `70-89/100`: `NEEDS ATTENTION`
   - `< 70/100`: `CRITICAL`
3. Present the results using the **Output Format** below, highlighting actionable remediation (creating a vector index, refreshing `NULL` embeddings, or re-embedding rows with mismatched dimensions).

### 4. Refresh Missing Embeddings (and Optional Pre-Sync)

1. Before writing, check how many rows qualify (`vector_column IS NULL AND text_column IS NOT NULL`) using the dry-run query in `templates/diagnostic_and_refresh.sql`.
2. Inform the user that `refresh_missing_embeddings` updates qualifying rows in all active (`is_active = 'Y'`) `VHT_CONFIG` tables and executes `COMMIT` every 100 rows plus at the end of each table.
3. If an ETL or materialized-view refresh must run first, validate the procedure name in `USER_OBJECTS` and run `vector_health_toolkit.sync_source_data('<validated_procedure_call>');`.
4. Execute `vector_health_toolkit.refresh_missing_embeddings;` with `SET SERVEROUTPUT ON SIZE UNLIMITED` so any per-row errors logged via `DBMS_OUTPUT` are visible.
5. Re-run `check_system_health()` to confirm `Missing Embeddings` dropped and the Table Health Score improved.

## Expected Output Format

### Raw Diagnostic Report Example

```text
Oracle Vector Health Toolkit - System Report
==============================================
Timestamp: 26-DEC-2026 10:15:00

Table: KNOWLEDGE_BASE
----------------------------------------------
Total Documents:      1250
Average Doc Size:     642 chars
Missing Embeddings:   125 (10%)
Vector Index Present: NO (WARNING: -25 Score)
Invalid Dimensions:   0 (OK)
Sample Vector Format: FLOAT32
Sample Vector Dims:   384 (Expected: 384)
Table Health Score:   72/100
Overall Status:       NEEDS ATTENTION
```

### Agent Summary Format

When reporting back to the user, summarize each audited table in a concise Markdown table followed by prioritized remediation steps:

| Table | Total Docs | Missing Embeddings | Vector Index | Invalid Dims | Score | Status |
| :--- | ---: | ---: | :--- | ---: | ---: | :--- |
| `KNOWLEDGE_BASE` | 1250 | 125 (10%) | NO | 0 | 72/100 | NEEDS ATTENTION |

Followed by:
- **Findings**: Which penalties lowered the score (for example, `-25` missing vector index, `-3` for 10% missing embeddings).
- **Recommended Next Actions**: Concrete SQL commands or toolkit calls to resolve each finding.

## Common Caveats and Gotchas

- **`@@` include errors in `install.sql`**: `install.sql` uses `@@vector_health_toolkit.pks` and `@@vector_health_toolkit.pkb`, which fail with `SP2-0310` if `install.sql` is copied alone into a temporary directory. Use `scripts/install_standalone.sql` in that case.
- **Wrong schema (`SYS` vs table owner)**: `VHT_CONFIG` lookup and vector index detection query `USER_TABLES` and `USER_IND_COLUMNS`. Installing as `SYS` or a different schema causes `ORA-00942` or false `Vector Index Present: NO` results.
- **Zero-row table following a non-empty table**: In `check_system_health()`, `l_missing_pct` is only recalculated when `l_total_docs > 0`. If an active empty table (`Total Documents: 0`) is evaluated after a table with missing embeddings, verify `Missing Embeddings: 0` directly rather than relying on the printed percentage.
- **Index presence vs vector index type**: `check_system_health()` checks `USER_IND_COLUMNS` for any index on `vector_column`. Confirm actual vector index type (`HNSW` or `IVF`) and `VALID` status via `USER_INDEXES` when troubleshooting query performance.
- **Detailed diagnostics**: Read `references/architecture-and-scoring.md` for scoring math and index DDL, and `references/troubleshooting.md` when any `ORA-*` or compilation error occurs.
