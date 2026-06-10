-- ==============================================================================
-- Oracle Vector Health Toolkit - Sample Configuration
-- ==============================================================================

-- 1. Insert configuration for a generic 'KNOWLEDGE_BASE' table
INSERT INTO vht_config (
    table_name,
    doc_id_column,
    text_column,
    vector_column,
    expected_dimensions,
    embedding_function,
    is_active
) VALUES (
    'KNOWLEDGE_BASE',                     -- Target table name
    'DOC_ID',                             -- Primary key or unique identifier column
    'CONTENT',                            -- Text chunk/document column (CLOB or VARCHAR2)
    'EMBEDDING',                          -- Vector column name
    384,                                  -- Expected dimensions (e.g., 384 for E5-small)
    'MY_AI_PKG.GENERATE_EMBEDDING',       -- Function to generate embeddings (must take text, return VECTOR)
    'Y'                                   -- Is this configuration active?
);

COMMIT;
