-- ==============================================================================
-- Oracle Vector Health Toolkit - Diagnostic and Refresh Runbook Templates
-- Compatibility: Oracle AI Database 23ai / 26ai
-- Usage: Run sections selectively in SQLcl or SQL*Plus.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. Pre-Flight Environment Checks (Read-Only)
-- ------------------------------------------------------------------------------
SELECT product, version_full
FROM product_component_version
WHERE product LIKE 'Oracle%';

SELECT USER AS current_schema,
       SYS_CONTEXT('USERENV', 'CON_NAME') AS container_name,
       SYS_CONTEXT('USERENV', 'SERVICE_NAME') AS service_name
FROM dual;

-- Discover VECTOR columns in the current schema:
SELECT table_name, column_name, data_type
FROM user_tab_columns
WHERE data_type = 'VECTOR'
ORDER BY table_name, column_name;

-- Check vector indexes in the current schema:
SELECT i.index_name,
       i.table_name,
       c.column_name,
       i.index_type,
       i.status
FROM user_indexes i
JOIN user_ind_columns c
  ON c.index_name = i.index_name
 AND c.table_name = i.table_name
WHERE c.column_name IN (
    SELECT column_name
    FROM user_tab_columns
    WHERE data_type = 'VECTOR'
)
ORDER BY i.table_name, i.index_name;

-- Verify toolkit installation status:
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('VHT_CONFIG', 'VECTOR_HEALTH_TOOLKIT')
ORDER BY object_type, object_name;

-- ------------------------------------------------------------------------------
-- 2. Run System Health Diagnostics (Read-Only)
-- Uses SELECT ... FROM dual with SET LONG to avoid DBMS_OUTPUT's 32KB line limit
-- when many tables are registered in VHT_CONFIG.
-- ------------------------------------------------------------------------------
SET LONG 1000000;
SET LONGCHUNKSIZE 1000000;
SET PAGESIZE 0;
SET LINESIZE 32767;
SET TRIMSPOOL ON;
SET HEADING OFF;
SET FEEDBACK OFF;

SELECT vector_health_toolkit.check_system_health() FROM dual;

-- Alternative PL/SQL block (suitable when output is under 32 KB):
/*
SET SERVEROUTPUT ON SIZE UNLIMITED;
DECLARE
    v_report CLOB;
BEGIN
    v_report := vector_health_toolkit.check_system_health();
    DBMS_OUTPUT.PUT_LINE(v_report);
END;
/
*/

-- ------------------------------------------------------------------------------
-- 3. Dry-Run Count of Missing Embeddings Before Refresh (Read-Only)
-- ------------------------------------------------------------------------------
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    l_missing NUMBER;
BEGIN
    FOR cfg IN (SELECT table_name, text_column, vector_column FROM vht_config WHERE is_active = 'Y') LOOP
        EXECUTE IMMEDIATE
            'SELECT COUNT(*) FROM ' || cfg.table_name ||
            ' WHERE ' || cfg.vector_column || ' IS NULL' ||
            ' AND ' || cfg.text_column || ' IS NOT NULL'
        INTO l_missing;
        DBMS_OUTPUT.PUT_LINE(cfg.table_name || ': ' || l_missing || ' rows queued for embedding refresh');
    END LOOP;
END;
/

-- ------------------------------------------------------------------------------
-- 4. Optional Pre-Refresh Source Data Sync (Mutating - Confirm First)
-- Validate procedure name in USER_OBJECTS before calling.
-- ------------------------------------------------------------------------------
/*
SET SERVEROUTPUT ON SIZE UNLIMITED;
BEGIN
    vector_health_toolkit.sync_source_data('<VALIDATED_PACKAGE.SYNC_PROCEDURE>');
END;
/
*/

-- ------------------------------------------------------------------------------
-- 5. Refresh Missing Embeddings (Mutating - Commits Every 100 Rows)
-- ------------------------------------------------------------------------------
/*
SET SERVEROUTPUT ON SIZE UNLIMITED;
BEGIN
    vector_health_toolkit.refresh_missing_embeddings();
END;
/
*/

-- ------------------------------------------------------------------------------
-- 6. Post-Refresh Verification (Read-Only)
-- ------------------------------------------------------------------------------
-- Re-run section 2 (`SELECT vector_health_toolkit.check_system_health() FROM dual;`)
-- to confirm missing embeddings decreased and Table Health Score improved.
