CREATE OR REPLACE PACKAGE vector_health_toolkit IS
    /* ==================================================================
       PACKAGE       : VECTOR_HEALTH_TOOLKIT
       DESCRIPTION   : Oracle Database 23ai/26ai Vector Search Administration.
                       Provides enterprise-grade utilities for validating, 
                       monitoring, and refreshing vector embeddings and indexes.
                       
       FEATURES      : - Automated embedding generation for missing vectors
                       - Vector dimension validation
                       - Vector index verification
                       - Comprehensive system health reporting
       ================================================================== */

    /************************************************************************
     * Procedure : sync_source_data
     * Purpose   : Generic data synchronization stub. Executes a provided
     *             PL/SQL statement or procedure call dynamically to sync
     *             external lookups or data sources before processing vectors.
     * Parameters: 
     *   p_sync_statement - The PL/SQL block or procedure name to execute.
     ************************************************************************/
    PROCEDURE sync_source_data(p_sync_statement IN VARCHAR2);

    /************************************************************************
     * Procedure : refresh_missing_embeddings
     * Purpose   : Refreshes missing embeddings for all active configurations 
     *             in the VHT_CONFIG table. Processes records in batches
     *             and commits safely to avoid long-running transactions.
     ************************************************************************/
    PROCEDURE refresh_missing_embeddings;

    /************************************************************************
     * Function  : check_system_health
     * Purpose   : Evaluates vector health metrics and generates a human-readable 
     *             diagnostic report. Includes a 0-100 health score based on 
     *             missing vectors, index presence, and dimension accuracy.
     * Returns   : CLOB containing the formatted diagnostic report.
     ************************************************************************/
    FUNCTION check_system_health RETURN CLOB;

END vector_health_toolkit;
/
