<div align="center">

# Oracle Vector Health Toolkit

**A robust, open-source PL/SQL package for administering Oracle Database 23ai and 26ai Vector Search environments.**

[![Oracle Version](https://img.shields.io/badge/Oracle-23ai%20%7C%2026ai-red.svg?style=flat-square&logo=oracle)](#supported-oracle-versions)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](#license)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg?style=flat-square)](#contributing)

<br/>

*Streamline vector dimension validation, index integrity checks, and missing embedding generation directly inside the database.*

---

</div>

## Table of Contents
- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Installation](#installation)
- [Quick Start Configuration](#quick-start-configuration)
- [Usage Guide](#usage-guide)
  - [1. Running Diagnostics](#1-running-diagnostics)
  - [2. Refreshing Vectors](#2-refreshing-vectors)
- [Roadmap](#roadmap)

---

## Overview

Managing massive Retrieval-Augmented Generation (RAG) vector embeddings requires constant monitoring to prevent "silent failures" where vectors are missing or dimensions don't match the expected AI model outputs. 

The **Oracle Vector Health Toolkit** solves this by providing a unified, metadata-driven PL/SQL package that scans your configured vector tables and automatically scores their health out of 100.

---

## Features

- **Generic Configuration Layer**: Connect the toolkit to *any* application table using the `VHT_CONFIG` metadata table. No hardcoded logic.
- **Automated Embedding Refresh**: Safely regenerates missing vectors with auto-commit batching to prevent transaction locks.
- **Vector Dimension Validation**: Continuously monitors vector attributes against expected dimension constraints (e.g., E5-small `384` dims).
- **Vector Index Verification**: Ensures your high-dimensional data is backed by an active vector index to preserve millisecond RAG performance.
- **Diagnostic Reporting**: Generates a fast, human-readable health score summarizing vector data integrity.

---

## Architecture

```mermaid
graph TD
    A[User / CI-CD] -->|1. Call check_system_health| B(VECTOR_HEALTH_TOOLKIT Package)
    B -->|2. Reads Config| C[(VHT_CONFIG Table)]
    C -->|Table A: KNOWLEDGE_BASE| D[Target Schema Tables]
    C -->|Table B: PATIENT_DOCS| D
    B -->|3. Dynamically Validates & Refreshes| D
    B -->|4. Returns Diagnostic CLOB| A
```

---

## Installation

Run the installation script as a privileged database user in an **Oracle 23ai** or **26ai** environment. This will create the configuration table and compile the package.

```bash
# Connect using SQLcl or SQL*Plus
sqlplus sys/password@//localhost:1521/FREEPDB1 as sysdba @install.sql
```

---

## Quick Start Configuration

Add your target vector tables to the `VHT_CONFIG` table. The toolkit will automatically discover them during health checks and refresh operations.

```sql
INSERT INTO vht_config (
    table_name,
    doc_id_column,
    text_column,
    vector_column,
    expected_dimensions,
    embedding_function
) VALUES (
    'KNOWLEDGE_BASE',                     -- Target table name
    'DOC_ID',                             -- Primary key
    'CONTENT',                            -- Text chunk column
    'EMBEDDING',                          -- Vector column name
    384,                                  -- Expected dimensions
    'MY_AI_PKG.GENERATE_EMBEDDING'        -- Your text-to-vector function
);
COMMIT;
```

---

## Usage Guide

### 1. Running Diagnostics

Execute the system health check to view a comprehensive diagnostic report of all configured vector tables.

```sql
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    v_report CLOB;
BEGIN
    v_report := vector_health_toolkit.check_system_health();
    DBMS_OUTPUT.PUT_LINE(v_report);
END;
/
```

#### Diagnostic Report Screenshot

![Health Diagnostic Terminal Output](./Screenshot_20260610_042311.png)

### 2. Refreshing Vectors

Automatically loop over all configured tables and invoke your embedding function for any missing vectors.

```sql
BEGIN
    -- Runs dynamically in batches of 100 with auto-commits
    vector_health_toolkit.refresh_missing_embeddings();
END;
/
```

#### Refresh Execution Screenshot

![Refreshing Vectors Terminal Output](./Screenshot_20260610_043552.png)

---

## Roadmap

- [ ] **Multi-Schema Support**: Cross-schema monitoring via Database Links / Proxy Auth.
- [ ] **APEX Dashboard Integration**: Plug-and-play Oracle APEX dashboard application.
- [ ] **Automated Alerting**: Trigger APEX Mail or webhooks if the Health Score drops below `80/100`.
- [ ] **Execution Plan Parsing**: Verify if queries are actually utilizing the `VECTOR INDEX`.

---

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
