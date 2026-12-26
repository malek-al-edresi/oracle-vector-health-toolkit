#!/usr/bin/env bash
# ==============================================================================
# Oracle Vector Health Toolkit - Skill Packaging & Validation Script
# Builds a clean, Agent Skills / Agensi-compliant ZIP archive with SKILL.md at
# the archive root and validates frontmatter, sync, security hygiene, and limits.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${REPO_ROOT}/dist"
OUT_ZIP="${1:-${OUT_DIR}/oracle-vector-health-toolkit-skill.zip}"

mkdir -p "$(dirname "${OUT_ZIP}")"

python3 - "${REPO_ROOT}" "${OUT_ZIP}" <<'PY'
import os
import re
import sys
import zipfile
from pathlib import Path

repo_root = Path(sys.argv[1]).resolve()
out_zip = Path(sys.argv[2]).resolve()

SKILL_FILES = [
    "SKILL.md",
    "LICENSE",
    "install.sql",
    "vector_health_toolkit.pks",
    "vector_health_toolkit.pkb",
    "config_example.sql",
    "usage_examples.sql",
    "scripts/install_standalone.sql",
    "templates/vht_config_template.sql",
    "templates/diagnostic_and_refresh.sql",
    "references/architecture-and-scoring.md",
    "references/troubleshooting.md",
]

ALLOWED_FRONTMATTER_FIELDS = {
    "name",
    "description",
    "license",
    "compatibility",
    "metadata",
    "allowed-tools",
}

DISALLOWED_EXTENSIONS = {
    ".exe", ".dll", ".so", ".dylib", ".bin", ".app", ".dmg",
    ".msi", ".deb", ".rpm", ".wasm", ".class", ".jar", ".war",
    ".png", ".jpg", ".jpeg", ".gif", ".pdf",
}

SECRET_PATTERNS = [
    (re.compile(r"(?i)sys/password"), "Hardcoded 'sys/password' credential"),
    (re.compile(r"\bsk-[A-Za-z0-9]{20,}\b"), "Possible API key (sk-...)"),
    (re.compile(r"\bghp_[A-Za-z0-9]{20,}\b"), "Possible GitHub token (ghp_...)"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "Possible AWS access key (AKIA...)"),
]

URL_PATTERN = re.compile(r"https?://", re.IGNORECASE)

errors = []
warnings = []

# 1. Verify all files exist and check disallowed extensions
for rel in SKILL_FILES:
    path = repo_root / rel
    if not path.is_file():
        errors.append(f"Missing required skill file: {rel}")
        continue
    if path.suffix.lower() in DISALLOWED_EXTENSIONS:
        errors.append(f"Disallowed file type in skill package: {rel}")

if errors:
    for err in errors:
        print(f"ERROR: {err}", file=sys.stderr)
    sys.exit(1)

# 2. Validate SKILL.md frontmatter and structure
skill_md_text = (repo_root / "SKILL.md").read_text(encoding="utf-8")
skill_md_lines = skill_md_text.splitlines()

if len(skill_md_lines) > 500:
    warnings.append(f"SKILL.md has {len(skill_md_lines)} lines (recommended <= 500).")

if not skill_md_lines or skill_md_lines[0].strip() != "---":
    errors.append("SKILL.md must start with YAML frontmatter delimiter '---' on line 1.")
else:
    end_idx = None
    for idx in range(1, len(skill_md_lines)):
        if skill_md_lines[idx].strip() == "---":
            end_idx = idx
            break
    if end_idx is None:
        errors.append("SKILL.md frontmatter is missing closing '---' delimiter.")
    else:
        fm_raw = "\n".join(skill_md_lines[1:end_idx])
        try:
            import yaml  # type: ignore
            fm = yaml.safe_load(fm_raw)
        except ModuleNotFoundError:
            # Minimal fallback parser when PyYAML is not installed
            fm = {}
            current_key = None
            for line in fm_raw.splitlines():
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                if not line.startswith(" ") and ":" in line:
                    k, v = line.split(":", 1)
                    k = k.strip()
                    v = v.strip()
                    if v in (">", ">-", "|", "|-", ""):
                        fm[k] = ""
                        current_key = k
                    else:
                        fm[k] = v.strip('"').strip("'")
                        current_key = None
                elif current_key and line.startswith("  "):
                    if current_key == "metadata":
                        if not isinstance(fm[current_key], dict):
                            fm[current_key] = {}
                        mk, mv = line.strip().split(":", 1)
                        fm[current_key][mk.strip()] = mv.strip().strip('"').strip("'")
                    else:
                        sep = " " if fm[current_key] else ""
                        fm[current_key] += sep + line.strip()

        if not isinstance(fm, dict):
            errors.append("SKILL.md frontmatter must be a YAML mapping.")
        else:
            extra_keys = set(fm.keys()) - ALLOWED_FRONTMATTER_FIELDS
            if extra_keys:
                errors.append(
                    f"Non-standard top-level frontmatter fields (breaks Agent Skills strict validation): {sorted(extra_keys)}"
                )

            name = fm.get("name")
            if not isinstance(name, str) or not name:
                errors.append("Frontmatter 'name' is required and must be a non-empty string.")
            else:
                if len(name) > 64:
                    errors.append(f"Frontmatter 'name' exceeds 64 chars ({len(name)}).")
                if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", name):
                    errors.append(
                        f"Frontmatter 'name' must use lowercase letters, digits, and single hyphens only: '{name}'."
                    )

            desc = fm.get("description")
            if not isinstance(desc, str) or not desc.strip():
                errors.append("Frontmatter 'description' is required and must be non-empty.")
            elif len(desc.strip()) > 1024:
                errors.append(f"Frontmatter 'description' exceeds 1024 chars ({len(desc.strip())}).")

            compat = fm.get("compatibility")
            if compat is not None:
                if not isinstance(compat, str) or len(compat.strip()) > 500:
                    errors.append("Frontmatter 'compatibility' must be a string <= 500 chars.")

            meta = fm.get("metadata")
            if meta is not None:
                if not isinstance(meta, dict) or not all(
                    isinstance(k, str) and isinstance(v, str) for k, v in meta.items()
                ):
                    errors.append("Frontmatter 'metadata' must be a map of string keys to string values.")

# 3. Verify referenced relative paths in SKILL.md exist in package
packaged_set = set(SKILL_FILES)
for match in re.finditer(r"`((?:scripts|templates|references)/[A-Za-z0-9._-]+)`", skill_md_text):
    ref_path = match.group(1)
    if ref_path not in packaged_set:
        errors.append(f"SKILL.md references '{ref_path}' which is not included in the package.")

# 4. Verify scripts/install_standalone.sql stays in sync with .pks and .pkb
standalone_text = (repo_root / "scripts/install_standalone.sql").read_text(encoding="utf-8")
for src_rel in ("vector_health_toolkit.pks", "vector_health_toolkit.pkb"):
    src_lines = [
        line.rstrip()
        for line in (repo_root / src_rel).read_text(encoding="utf-8").splitlines()
    ]
    standalone_norm = "\n".join(line.rstrip() for line in standalone_text.splitlines())
    src_norm = "\n".join(src_lines)
    if src_norm not in standalone_norm:
        errors.append(
            f"scripts/install_standalone.sql is out of sync with {src_rel}. Update install_standalone.sql before packaging."
        )

# 5. Security, link hygiene, and size checks across all packaged files
for rel in SKILL_FILES:
    path = repo_root / rel
    content = path.read_text(encoding="utf-8")
    size_bytes = path.stat().st_size

    if rel.startswith("scripts/") and size_bytes > 20 * 1024:
        warnings.append(f"Script '{rel}' is {size_bytes} bytes (> 20 KB Agensi review guideline).")

    if URL_PATTERN.search(content):
        errors.append(
            f"External URL detected in '{rel}' (Agensi Terms 6.3a disallows external website/repo links in packaged skill files)."
        )

    for pattern, label in SECRET_PATTERNS:
        if pattern.search(content):
            errors.append(f"{label} detected in '{rel}'.")

if warnings:
    for w in warnings:
        print(f"WARNING: {w}", file=sys.stderr)

if errors:
    for err in errors:
        print(f"ERROR: {err}", file=sys.stderr)
    sys.exit(1)

# 6. Build deterministic ZIP with SKILL.md at root
skill_md_count = sum(1 for rel in SKILL_FILES if Path(rel).name == "SKILL.md")
if skill_md_count != 1:
    print(f"ERROR: Expected exactly 1 SKILL.md in single-skill ZIP, found {skill_md_count}.", file=sys.stderr)
    sys.exit(1)

with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for rel in SKILL_FILES:
        abs_path = repo_root / rel
        # Normalize timestamps for reproducible archives
        zinfo = zipfile.ZipInfo(filename=rel, date_time=(2026, 1, 1, 0, 0, 0))
        zinfo.compress_type = zipfile.ZIP_DEFLATED
        zinfo.external_attr = 0o644 << 16
        zf.writestr(zinfo, abs_path.read_bytes())

zip_size = out_zip.stat().st_size
if zip_size > 50 * 1024 * 1024:
    print(f"ERROR: Output ZIP exceeds 50 MB limit ({zip_size} bytes).", file=sys.stderr)
    sys.exit(1)

print(f"Validation passed! Built skill archive: {out_zip} ({zip_size:,} bytes)")
print("Packaged files:")
for rel in SKILL_FILES:
    sz = (repo_root / rel).stat().st_size
    print(f"  - {rel} ({sz:,} bytes)")
PY
