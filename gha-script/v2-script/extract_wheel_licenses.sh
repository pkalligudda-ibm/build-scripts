#!/usr/bin/env bash
# extract_wheel_licenses.sh — Extract SPDX license identifiers from ScanCode
# JSON outputs produced by the wheel scan, and write a per-wheel _licenses.json.
#
# Usage:
#   extract_wheel_licenses.sh <scan_workspace> <repo_root>
set -euo pipefail

ROOT="${1:?scan workspace required}"
REPO_ROOT="${2:?repository root required}"
cd "$ROOT"
mkdir -p wheel

echo "============================================================"
echo "  V2 Wheel License Extraction (ScanCode)"
echo "  Workspace : ${ROOT}"
echo "============================================================"

shopt -s nullglob
files=(wheel/*_output.json)

valid_files=()
for f in "${files[@]}"; do
  if [[ "$f" != *_grype_output.json && "$f" != *_syft_output.json && "$f" != *_licenses.json ]]; then
    valid_files+=("$f")
  fi
done

if [ "${#valid_files[@]}" -eq 0 ]; then
  echo "  No ScanCode wheel JSON files found; skipping license extraction."
  echo "============================================================"
  exit 0
fi

echo "  ScanCode JSON files found: ${#valid_files[@]}"
echo ""

for json_file in "${valid_files[@]}"; do
  echo "--- $(basename "$json_file") ---"

  licenses=$(python3 "$REPO_ROOT/gha-script/v2-script/licenses_extract_script.py" "$json_file")

  if [ -n "$licenses" ]; then
    echo "  Licenses: $licenses"
  else
    echo "  Licenses: (no licenses detected)"
  fi

  # Write _licenses.json alongside the source JSON
  python3 - "$json_file" "$licenses" <<'PY'
import json
import sys
from pathlib import Path

source = Path(sys.argv[1])
out = source.with_name(source.stem + "_licenses.json")
out.write_text(json.dumps({"source": source.name, "licenses": sys.argv[2].split(", ") if sys.argv[2] else []}, indent=2) + "\n")
PY

  echo ""
done

echo "============================================================"
echo "  License extraction complete."
echo "  Output files:"
for f in wheel/*_licenses.json; do
  SIZE=$(du -sh "$f" | cut -f1)
  printf "    %-8s  %s\n" "${SIZE}" "$(basename "$f")"
done
echo "============================================================"

sudo chown -R "$(id -u):$(id -g)" "$ROOT" 2>/dev/null || true
sudo chmod -R u+rwX,go+rX "$ROOT" 2>/dev/null || true
