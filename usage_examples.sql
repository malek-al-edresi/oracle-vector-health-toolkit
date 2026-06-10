-- ==============================================================================
-- Oracle Vector Health Toolkit - Usage Examples
-- ==============================================================================

SET SERVEROUTPUT ON;

-- 1. Generating a System Health Report
DECLARE
    v_report CLOB;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Running Oracle Vector Health Toolkit Diagnostics...');
    v_report := vector_health_toolkit.check_system_health();
    DBMS_OUTPUT.PUT_LINE(v_report);
END;
/

-- 2. Refreshing Missing Embeddings
-- This will iterate through VHT_CONFIG, finding rows where the vector column 
-- is NULL but the text column is populated, and invoke the embedding function.
BEGIN
    DBMS_OUTPUT.PUT_LINE('Starting Vector Embedding Refresh...');
    vector_health_toolkit.refresh_missing_embeddings();
    DBMS_OUTPUT.PUT_LINE('Refresh completed.');
END;
/

-- 3. Syncing External Source Data (Optional)
-- Executes a custom PL/SQL block prior to vector operations, 
-- useful if your vector table is a materialized view or fed by external lookups.
BEGIN
    vector_health_toolkit.sync_source_data('my_etl_pkg.refresh_knowledge_base');
END;
/
