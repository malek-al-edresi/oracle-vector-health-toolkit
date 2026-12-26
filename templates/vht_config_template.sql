-- ==============================================================================
-- Oracle Vector Health Toolkit - Configuration Templates (VHT_CONFIG)
-- Compatibility: Oracle AI Database 23ai / 26ai
-- Instructions: Replace placeholder identifiers (<...>) with values validated
--               against USER_TAB_COLUMNS and USER_OBJECTS before executing.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- Pattern A: Register a table with an existing PL/SQL embedding function
-- Contract: <EMBEDDING_FUNCTION> must accept CLOB (or text) and return VECTOR.
-- ------------------------------------------------------------------------------
INSERT INTO vht_config (
    table_name,
    doc_id_column,
    text_column,
    vector_column,
    expected_dimensions,
    embedding_function,
    is_active
) VALUES (
    '<TABLE_NAME>',                       -- e.g., 'KNOWLEDGE_BASE'
    '<DOC_ID_COLUMN>',                    -- e.g., 'DOC_ID' (primary key / unique key)
    '<TEXT_COLUMN>',                      -- e.g., 'CONTENT' (CLOB or VARCHAR2)
    '<VECTOR_COLUMN>',                    -- e.g., 'EMBEDDING' (VECTOR column)
    384,                                  -- Expected vector dimensions (e.g., 384, 768, 1024, 1536)
    '<SCHEMA_OR_PKG.EMBEDDING_FUNCTION>', -- e.g., 'MY_AI_PKG.GENERATE_EMBEDDING'
    'Y'                                   -- 'Y' = active, 'N' = paused
);
COMMIT;

-- ------------------------------------------------------------------------------
-- Pattern B: Wrapper for an in-database ONNX embedding model (Oracle 23ai/26ai)
-- Use this when embeddings are generated via VECTOR_EMBEDDING(<model> USING ...).
-- Replace <ONNX_MODEL_NAME> with a loaded model from USER_MINING_MODELS.
-- ------------------------------------------------------------------------------
/*
CREATE OR REPLACE FUNCTION vht_embed_onnx(p_text IN CLOB)
    RETURN VECTOR
IS
    l_vector VECTOR;
BEGIN
    SELECT VECTOR_EMBEDDING(<ONNX_MODEL_NAME> USING p_text AS DATA)
    INTO l_vector
    FROM dual;

    RETURN l_vector;
END vht_embed_onnx;
/

INSERT INTO vht_config (
    table_name,
    doc_id_column,
    text_column,
    vector_column,
    expected_dimensions,
    embedding_function,
    is_active
) VALUES (
    '<TABLE_NAME>',
    '<DOC_ID_COLUMN>',
    '<TEXT_COLUMN>',
    '<VECTOR_COLUMN>',
    384,
    'VHT_EMBED_ONNX',
    'Y'
);
COMMIT;
*/

-- ------------------------------------------------------------------------------
-- Pattern C: Wrapper for DBMS_VECTOR.UTL_TO_EMBEDDING
-- Use this when using an Oracle-managed credential already configured in the DB.
-- Do NOT hardcode API keys in SQL; reference a stored DBMS_VECTOR credential.
-- ------------------------------------------------------------------------------
/*
CREATE OR REPLACE FUNCTION vht_embed_provider(p_text IN CLOB)
    RETURN VECTOR
IS
    l_params JSON;
BEGIN
    l_params := JSON(
        '{"provider": "<PROVIDER_NAME>", ' ||
        '"credential_name": "<ORACLE_CREDENTIAL_NAME>", ' ||
        '"model": "<MODEL_IDENTIFIER>"}'
    );
    RETURN DBMS_VECTOR.UTL_TO_EMBEDDING(p_text, l_params);
END vht_embed_provider;
/

INSERT INTO vht_config (
    table_name,
    doc_id_column,
    text_column,
    vector_column,
    expected_dimensions,
    embedding_function,
    is_active
) VALUES (
    '<TABLE_NAME>',
    '<DOC_ID_COLUMN>',
    '<TEXT_COLUMN>',
    '<VECTOR_COLUMN>',
    1024,
    'VHT_EMBED_PROVIDER',
    'Y'
);
COMMIT;
*/

-- ------------------------------------------------------------------------------
-- Management Helpers: Inspect, Pause, Resume, or Update Dimensions
-- ------------------------------------------------------------------------------
-- Inspect active and inactive registrations:
SELECT config_id,
       table_name,
       doc_id_column,
       text_column,
       vector_column,
       expected_dimensions,
       embedding_function,
       is_active
FROM vht_config
ORDER BY config_id;

-- Pause a table during maintenance or model migration:
-- UPDATE vht_config
-- SET is_active = 'N', updated_at = SYSTIMESTAMP
-- WHERE table_name = '<TABLE_NAME>';
-- COMMIT;

-- Update expected dimensions after migrating to a new embedding model:
-- UPDATE vht_config
-- SET expected_dimensions = 768,
--     embedding_function = '<NEW_EMBEDDING_FUNCTION>',
--     updated_at = SYSTIMESTAMP
-- WHERE table_name = '<TABLE_NAME>';
-- COMMIT;
