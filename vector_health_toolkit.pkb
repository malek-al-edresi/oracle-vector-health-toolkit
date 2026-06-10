CREATE OR REPLACE PACKAGE BODY vector_health_toolkit IS
    /* ==================================================================
       PACKAGE BODY  : VECTOR_HEALTH_TOOLKIT
       DESCRIPTION   : Implementation of the Oracle Vector Health Toolkit.
                       Uses dynamic SQL driven by the VHT_CONFIG table to 
                       support generic schemas and vector configurations.
       ================================================================== */

    PROCEDURE sync_source_data(p_sync_statement IN VARCHAR2) IS
    BEGIN
        IF p_sync_statement IS NOT NULL THEN
            DBMS_OUTPUT.PUT_LINE('Executing synchronization statement...');
            EXECUTE IMMEDIATE 'BEGIN ' || p_sync_statement || '; END;';
            DBMS_OUTPUT.PUT_LINE('Synchronization complete.');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Error in sync_source_data: ' || SQLERRM);
            RAISE_APPLICATION_ERROR(-20000, 'Data sync failed: ' || SQLERRM);
    END sync_source_data;


    PROCEDURE refresh_missing_embeddings IS
        l_sql             VARCHAR2(32767);
        l_cursor          SYS_REFCURSOR;
        l_doc_id          VARCHAR2(4000);
        l_doc_text        CLOB;
        l_count           NUMBER := 0;
        l_config_count    NUMBER := 0;
    BEGIN
        -- Iterate through all active vector table configurations
        FOR cfg IN (SELECT * FROM vht_config WHERE is_active = 'Y') LOOP
            l_config_count := l_config_count + 1;
            DBMS_OUTPUT.PUT_LINE('Processing table: ' || cfg.table_name);
            l_count := 0;
            
            -- Dynamic cursor to fetch records with text but missing embeddings
            l_sql := 'SELECT ' || cfg.doc_id_column || ', ' || cfg.text_column || 
                     ' FROM ' || cfg.table_name || 
                     ' WHERE ' || cfg.vector_column || ' IS NULL' ||
                     ' AND ' || cfg.text_column || ' IS NOT NULL';
            
            OPEN l_cursor FOR l_sql;
            LOOP
                FETCH l_cursor INTO l_doc_id, l_doc_text;
                EXIT WHEN l_cursor%NOTFOUND;
                
                BEGIN
                    -- Dynamically invoke the configured embedding function.
                    -- Note: The function must accept a CLOB and return a VECTOR.
                    EXECUTE IMMEDIATE 
                        'UPDATE ' || cfg.table_name || 
                        ' SET ' || cfg.vector_column || ' = ' || cfg.embedding_function || '(:text) ' ||
                        ' WHERE ' || cfg.doc_id_column || ' = :id'
                    USING l_doc_text, l_doc_id;
                    
                    l_count := l_count + 1;
                    
                    -- Check for commit every 100 records to avoid long-running transactions and potential locks.
                    CASE MOD(l_count, 100)
                        WHEN 0 THEN COMMIT;
                        ELSE NULL;
                    END CASE;
                    
                EXCEPTION
                    WHEN OTHERS THEN
                        DBMS_OUTPUT.PUT_LINE('Error updating document ID ' || l_doc_id || ': ' || SQLERRM);
                END;
            END LOOP;
            CLOSE l_cursor;
            
            COMMIT;
            DBMS_OUTPUT.PUT_LINE('Processed ' || l_count || ' missing embeddings for ' || cfg.table_name);
        END LOOP;
        
        IF l_config_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No active configurations found in VHT_CONFIG.');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            IF l_cursor%ISOPEN THEN
                CLOSE l_cursor;
            END IF;
            RAISE_APPLICATION_ERROR(-20001, 'Error in refresh_missing_embeddings: ' || SQLERRM);
    END refresh_missing_embeddings;


    FUNCTION check_system_health RETURN CLOB IS
        l_report                CLOB := '';
        l_total_docs            NUMBER := 0;
        l_missing_embeddings    NUMBER := 0;
        l_avg_doc_size          NUMBER := 0;
        l_index_exists          NUMBER := 0;
        l_bad_dim               NUMBER := 0;
        l_dimension_count       NUMBER := 0;
        l_dimension_format      VARCHAR2(100);
        l_health_score          NUMBER := 100;
        l_missing_pct           NUMBER := 0;
        l_bad_dim_pct           NUMBER := 0;
    BEGIN
        l_report := 'Oracle Vector Health Toolkit - System Report' || CHR(10) ||
                    '==============================================' || CHR(10) ||
                    'Timestamp: ' || TO_CHAR(SYSDATE, 'DD-MON-YYYY HH24:MI:SS') || CHR(10) || CHR(10);
        
        FOR cfg IN (SELECT * FROM vht_config WHERE is_active = 'Y') LOOP
            -- Base Health Score (0-100)
            l_health_score := 100;
            
            l_report := l_report || 'Table: ' || cfg.table_name || CHR(10);
            l_report := l_report || '----------------------------------------------' || CHR(10);
            
            -- 1. Total Documents
            EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || cfg.table_name INTO l_total_docs;
            
            -- 2. Missing Embeddings
            EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || cfg.table_name || ' WHERE ' || cfg.vector_column || ' IS NULL' INTO l_missing_embeddings;
            
            -- 3. Average Document Size
            EXECUTE IMMEDIATE 'SELECT NVL(AVG(DBMS_LOB.GETLENGTH(' || cfg.text_column || ')), 0) FROM ' || cfg.table_name || ' WHERE ' || cfg.text_column || ' IS NOT NULL' INTO l_avg_doc_size;
            
            -- 4. Check Vector Index Presence
            -- Verifies if any index exists on the configured vector column
            SELECT COUNT(*) INTO l_index_exists 
            FROM user_ind_columns 
            WHERE table_name = UPPER(cfg.table_name) 
              AND column_name = UPPER(cfg.vector_column);
            
            -- Penalty for missing vector index
            IF l_index_exists = 0 THEN
                l_health_score := l_health_score - 25;
            END IF;
            
            -- 5. Dimension Validation
            -- Checks how many existing embeddings do not match the expected dimensions
            EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || cfg.table_name || 
                              ' WHERE ' || cfg.vector_column || ' IS NOT NULL' ||
                              ' AND VECTOR_DIMENSION_COUNT(' || cfg.vector_column || ') != :dim' 
            INTO l_bad_dim USING cfg.expected_dimensions;
            
            -- 6. Sample Vector Format Verification
            BEGIN
                EXECUTE IMMEDIATE 'SELECT VECTOR_DIMENSION_COUNT(' || cfg.vector_column || '), ' ||
                                  'VECTOR_DIMENSION_FORMAT(' || cfg.vector_column || ') ' ||
                                  'FROM ' || cfg.table_name || ' WHERE ' || cfg.vector_column || ' IS NOT NULL AND ROWNUM = 1'
                INTO l_dimension_count, l_dimension_format;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    l_dimension_count := 0;
                    l_dimension_format := 'N/A';
            END;

            -- Calculate proportional deductions based on data anomalies
            IF l_total_docs > 0 THEN
                -- Deduct up to 30 points for missing embeddings
                l_missing_pct := (l_missing_embeddings / l_total_docs) * 100;
                l_health_score := l_health_score - LEAST(30, ROUND(l_missing_pct * 0.3)); 
                
                -- Deduct up to 30 points for bad dimensions
                l_bad_dim_pct := (l_bad_dim / l_total_docs) * 100;
                l_health_score := l_health_score - LEAST(30, ROUND(l_bad_dim_pct * 0.3)); 
            END IF;

            -- Ensure score stays within bounds
            l_health_score := GREATEST(0, l_health_score);

            -- Compile report section for the current table
            l_report := l_report || 'Total Documents:      ' || TO_CHAR(l_total_docs) || CHR(10) ||
                                    'Average Doc Size:     ' || TO_CHAR(ROUND(l_avg_doc_size)) || ' chars' || CHR(10) ||
                                    'Missing Embeddings:   ' || TO_CHAR(l_missing_embeddings) || ' (' || TO_CHAR(ROUND(l_missing_pct, 2)) || '%)' || CHR(10) ||
                                    'Vector Index Present: ' || CASE WHEN l_index_exists > 0 THEN 'YES' ELSE 'NO (WARNING: -25 Score)' END || CHR(10) ||
                                    'Invalid Dimensions:   ' || CASE WHEN l_bad_dim > 0 THEN TO_CHAR(l_bad_dim) || ' (WARNING)' ELSE '0 (OK)' END || CHR(10) ||
                                    'Sample Vector Format: ' || l_dimension_format || CHR(10) ||
                                    'Sample Vector Dims:   ' || TO_CHAR(l_dimension_count) || ' (Expected: ' || TO_CHAR(cfg.expected_dimensions) || ')' || CHR(10) ||
                                    'Table Health Score:   ' || TO_CHAR(l_health_score) || '/100' || CHR(10) ||
                                    'Overall Status:       ' || CASE WHEN l_health_score >= 90 THEN 'HEALTHY' 
                                                                     WHEN l_health_score >= 70 THEN 'NEEDS ATTENTION' 
                                                                     ELSE 'CRITICAL' END || CHR(10) || CHR(10);
        END LOOP;
        
        RETURN l_report;
    EXCEPTION
        WHEN OTHERS THEN
            RAISE_APPLICATION_ERROR(-20002, 'Error in check_system_health: ' || SQLERRM);
    END check_system_health;

END vector_health_toolkit;
/
