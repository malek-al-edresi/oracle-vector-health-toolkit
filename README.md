<div align="center">

# Oracle Vector Health Toolkit

**A robust, open-source PL/SQL package for administering Oracle Database 23ai and 26ai Vector Search environments.**

[![Oracle Version](https://img.shields.io/badge/Oracle-23ai%20%7C%2026ai-red.svg?style=flat-square&logo=oracle)](#installation)
[![Agent Skill](https://img.shields.io/badge/Agent%20Skill-SKILL.md-purple.svg?style=flat-square)](#agent-skill)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](#license)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg?style=flat-square)](#roadmap)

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
- [Agent Skill](#agent-skill)
  - [Skill Structure](#skill-structure)
  - [Using with AI Coding Agents](#using-with-ai-coding-agents)
  - [Packaging the Skill ZIP](#packaging-the-skill-zip)
- [Roadmap](#roadmap)
- [License](#license)

---

## Overview

Managing massive Retrieval-Augmented Generation (RAG) vector embeddings requires constant monitoring to prevent "silent failures" where vectors are missing or dimensions don't match the expected AI model outputs. 

The **Oracle Vector Health Toolkit** solves this by providing a unified, metadata-driven PL/SQL package that scans your configured vector tables and automatically scores their health out of 100.

> **Note:** "Health" in this toolkit refers to **Oracle Database vector and index health** (embedding completeness, dimension accuracy, and vector index presence inside Oracle AI Database 23ai/26ai), not medical or clinical health data.

---

## Features

- **Generic Configuration Layer**: Connect the toolkit to *any* application table using the `VHT_CONFIG` metadata table. No hardcoded logic.
- **Automated Embedding Refresh**: Safely regenerates missing vectors with auto-commit batching to prevent transaction locks.
- **Vector Dimension Validation**: Continuously monitors vector attributes against expected dimension constraints (e.g., E5-small `384` dims).
- **Vector Index Verification**: Ensures your high-dimensional data is backed by an active vector index to preserve millisecond RAG performance.
- **Diagnostic Reporting**: Generates a fast, human-readable health score summarizing vector data integrity.
- **Agent Skill Ready**: Ships with a standards-compliant [`SKILL.md`](./SKILL.md), self-contained SQL installer, templates, and references for AI coding agents and skill marketplaces.

---

## Architecture

```mermaid
graph TD
    A[User / AI Agent / CI-CD] -->|1. Call check_system_health| B(VECTOR_HEALTH_TOOLKIT Package)
    B -->|2. Reads Config| C[(VHT_CONFIG Table)]
    C -->|Table A: KNOWLEDGE_BASE| D[Target Schema Tables]
    C -->|Table B: PATIENT_DOCS| D
    B -->|3. Dynamically Validates & Refreshes| D
    B -->|4. Returns Diagnostic CLOB| A
```

---

## Installation

Run the installation script in the **target application schema that owns your vector tables** on an **Oracle AI Database 23ai** or **26ai** environment (`CREATE TABLE` and `CREATE PROCEDURE` privileges required). This will create the `VHT_CONFIG` table and compile the `VECTOR_HEALTH_TOOLKIT` package.

```bash
# Connect using SQLcl or SQL*Plus from the repository root
sql <schema_user>@//<host>:<port>/<service_name> @install.sql

# Or run the self-contained single-file installer from any directory
sql <schema_user>@//<host>:<port>/<service_name> @scripts/install_standalone.sql
```

---

## Quick Start Configuration

Add your target vector tables to the `VHT_CONFIG` table. The toolkit will automatically discover them during health checks and refresh operations. See [`config_example.sql`](./config_example.sql) or [`templates/vht_config_template.sql`](./templates/vht_config_template.sql) for ONNX and `DBMS_VECTOR` wrapper examples.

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

For schemas with many registered tables (reports over 32 KB), query the function directly in SQL with `SET LONG 1000000; SELECT vector_health_toolkit.check_system_health() FROM dual;` (see [`templates/diagnostic_and_refresh.sql`](./templates/diagnostic_and_refresh.sql)).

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

## Agent Skill

This repository is packaged as a portable **Agent Skill** following the open `SKILL.md` specification. It runs entirely on the user's side against the user's own **Oracle AI Database 23ai or 26ai** instance (no external hosted server required).

### Skill Structure

| Path | Purpose |
| :--- | :--- |
| [`SKILL.md`](./SKILL.md) | Agent Skill entry point with YAML frontmatter, prerequisites, guardrails, and step-by-step workflows |
| [`scripts/install_standalone.sql`](./scripts/install_standalone.sql) | Self-contained single-file SQL installer (no relative `@@` includes, ideal for isolated agent execution) |
| [`templates/vht_config_template.sql`](./templates/vht_config_template.sql) | Ready-to-customize `VHT_CONFIG` templates (custom PL/SQL, in-DB ONNX `VECTOR_EMBEDDING`, and `DBMS_VECTOR`) |
| [`templates/diagnostic_and_refresh.sql`](./templates/diagnostic_and_refresh.sql) | Pre-flight checks, full-CLOB diagnostics, dry-run missing-vector counts, batch refresh, and sync templates |
| [`references/architecture-and-scoring.md`](./references/architecture-and-scoring.md) | `VHT_CONFIG` schema, PL/SQL API reference, exact 0-100 scoring math, and HNSW/IVF vector index DDL |
| [`references/troubleshooting.md`](./references/troubleshooting.md) | Common `ORA-*` errors, schema pitfalls, CLOB truncation fixes, and runtime edge cases |
| [`scripts/package_skill.sh`](./scripts/package_skill.sh) | Builds and validates a clean ZIP archive with `SKILL.md` at the root for Agensi or Claude Desktop upload |

### Using with AI Coding Agents

Install the skill into your agent's skills directory (for Antigravity, Codex CLI, Cursor, GitHub Copilot, Gemini CLI, or Claude Code):

```bash
# Shared Agent Skills path (Antigravity, Codex, Cursor, Copilot, Gemini CLI)
git clone https://github.com/malek-al-edresi/oracle-vector-health-toolkit .agents/skills/oracle-vector-health-toolkit

# Claude Code path
git clone https://github.com/malek-al-edresi/oracle-vector-health-toolkit .claude/skills/oracle-vector-health-toolkit
```

### Packaging the Skill ZIP

To generate a validated ZIP package ready for Agensi.io or Claude Desktop upload (`SKILL.md` at the ZIP root, excluding images, `.git`, and repo-only files):

```bash
./scripts/package_skill.sh
```

This runs frontmatter, sync, link-hygiene, and secret checks and writes the archive to `dist/oracle-vector-health-toolkit-skill.zip`.

---

## Roadmap

- [ ] **Multi-Schema Support**: Cross-schema monitoring via Database Links / Proxy Auth.
- [ ] **APEX Dashboard Integration**: Plug-and-play Oracle APEX dashboard application.
- [ ] **Automated Alerting**: Trigger APEX Mail or webhooks if the Health Score drops below `80/100`.
- [ ] **Execution Plan Parsing**: Verify if queries are actually utilizing the `VECTOR INDEX`.

---

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
