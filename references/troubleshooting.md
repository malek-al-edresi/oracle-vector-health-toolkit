# Troubleshooting Guide

Common errors, schema pitfalls, and runtime edge cases when installing or operating **Oracle Vector Health Toolkit** on Oracle AI Database 23ai and 26ai.

## 1. Installation and Environment Errors

### `SP2-0310: unable to open file "vector_health_toolkit.pks"`

- **Cause**: `install.sql` uses relative SQL*Plus/SQLcl includes (`@@vector_health_toolkit.pks` and `@@vector_health_toolkit.pkb`). Running `install.sql` from a temporary path or another working directory without the sibling `.pks` and `.pkb` files fails.
- **Fix**: Run the self-contained single-file installer `scripts/install_standalone.sql` instead, or run `install.sql` from the toolkit root directory where `.pks` and `.pkb` reside alongside it.

### `ORA-00904: "VECTOR_DIMENSION_COUNT": invalid identifier` or `ORA-00902: invalid datatype`

- **Cause**: Connected to an Oracle Database release earlier than 23ai (such as 19c or 21c), which lacks native `VECTOR` datatype and `VECTOR_DIMENSION_COUNT` / `VECTOR_DIMENSION_FORMAT` SQL functions.
- **Fix**: Verify version via `SELECT product, version_full FROM product_component_version WHERE product LIKE 'Oracle%';` and connect to an Oracle AI Database 23ai or 26ai instance.

### `ORA-01031: insufficient privileges`

- **Cause**: The connected schema lacks `CREATE TABLE`, `CREATE PROCEDURE`, or `UPDATE` privileges on target vector tables.
- **Fix**: Connect as the application schema that owns the vector tables and request `CREATE TABLE` and `CREATE PROCEDURE` grants (plus `EXECUTE` on any external embedding package or `DBMS_VECTOR` if used) from the DBA.

### `ORA-00942: table or view does not exist` or False `Vector Index Present: NO`

- **Cause**: Toolkit was installed under `SYS` or a different monitoring schema than the owner of the vector tables. `install.sql` queries `USER_TABLES`, and `check_system_health()` queries `USER_IND_COLUMNS` and unqualified `cfg.table_name`.
- **Fix**: Install `VHT_CONFIG` and `VECTOR_HEALTH_TOOLKIT` directly in the schema that owns the vector tables.

## 2. Diagnostic Report (`check_system_health`) Issues

### `ORA-06502: PL/SQL: numeric or value error` When Printing Report

- **Cause**: `DBMS_OUTPUT.PUT_LINE(v_report)` fails if the returned `CLOB` exceeds 32,767 bytes (for example, when many tables are registered in `VHT_CONFIG`).
- **Fix**: Query the function directly in SQL instead of passing the full CLOB to `DBMS_OUTPUT.PUT_LINE`:
  ```sql
  SET LONG 1000000
  SET LONGCHUNKSIZE 1000000
  SELECT vector_health_toolkit.check_system_health() FROM dual;
  ```

### Empty Report Body (Only Header Printed)

- **Cause**: No rows in `VHT_CONFIG` have `is_active = 'Y'`.
- **Fix**: Inspect `SELECT config_id, table_name, is_active FROM vht_config;` and insert or activate (`is_active = 'Y'`) the target tables.

### Empty Table Displays Previous Table's Missing Percentage

- **Cause**: In `vector_health_toolkit.pkb`, `l_missing_pct` is initialized before the `FOR cfg IN (...)` loop and recalculated only inside `IF l_total_docs > 0 THEN`. If an active table with `0` rows is evaluated after a table that had missing embeddings, the score calculation remains accurate (`0` missing-embedding deduction), but the printed percentage in parentheses reflects the prior iteration's value.
- **Fix**: When `Total Documents: 0`, treat `Missing Embeddings: 0` as `0%` regardless of the parenthesized percentage, or pause empty staging tables with `is_active = 'N'`.

### `Invalid Dimensions: N (WARNING)`

- **Cause**: One or more stored vectors have a dimension count that differs from `vht_config.expected_dimensions` (commonly after switching embedding models without re-embedding older rows).
- **Fix**:
  1. Identify affected rows:
     ```sql
     SELECT <doc_id_column>, VECTOR_DIMENSION_COUNT(<vector_column>) AS actual_dims
     FROM <table_name>
     WHERE <vector_column> IS NOT NULL
       AND VECTOR_DIMENSION_COUNT(<vector_column>) != <expected_dimensions>;
     ```
  2. Confirm whether `expected_dimensions` in `VHT_CONFIG` should be updated OR whether mismatched rows should be cleared (`SET <vector_column> = NULL`) and regenerated with `vector_health_toolkit.refresh_missing_embeddings()`. Always ask the user before clearing existing vectors.

## 3. Refresh (`refresh_missing_embeddings`) and Sync Errors

### `Error updating document ID <id>: ORA-00904` or `ORA-06553`

- **Cause**: The configured `embedding_function` in `VHT_CONFIG` does not exist in the current schema, lacks `EXECUTE` privilege, or has a parameter signature incompatible with `<embedding_function>(:text)` where `:text` is a `CLOB`.
- **Fix**:
  1. Verify the object exists and is `VALID` in `USER_OBJECTS` or `ALL_OBJECTS`.
  2. Test the function standalone on one row:
     ```sql
     SELECT <embedding_function>(<text_column>)
     FROM <table_name>
     WHERE <text_column> IS NOT NULL
       AND ROWNUM = 1;
     ```
  3. If using an in-database ONNX model (`VECTOR_EMBEDDING`) or `DBMS_VECTOR.UTL_TO_EMBEDDING`, wrap it in a single-argument PL/SQL function (see `templates/vht_config_template.sql`).

### `Error updating document ID <id>: ORA-51803` (Vector Dimension Mismatch)

- **Cause**: The target column has a fixed dimension definition (for example `VECTOR(384, FLOAT32)`), and the embedding function returned a vector of a different dimension count.
- **Fix**: Verify the model output dimensions match both the table column definition (`USER_TAB_COLUMNS`) and `vht_config.expected_dimensions`.

### `ORA-20001: Error in refresh_missing_embeddings`

- **Cause**: A table-level error occurred before row iteration (typically an invalid `table_name`, `doc_id_column`, `text_column`, or `vector_column` in `VHT_CONFIG`).
- **Fix**: Cross-check every identifier in `VHT_CONFIG` against `USER_TAB_COLUMNS` and correct any typos.

### `ORA-20000: Data sync failed`

- **Cause**: `sync_source_data(p_sync_statement)` raised an exception while executing `BEGIN <p_sync_statement>; END;`.
- **Fix**: Inspect the trailing `SQLERRM` detail, verify the procedure exists and compiles cleanly (`SHOW ERRORS`), and confirm no extra trailing semicolon was passed inside `p_sync_statement` (the package appends `; END;`).
