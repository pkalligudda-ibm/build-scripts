#!/usr/bin/env bash
# scan_wheel.sh — Run a ScanCode license scan on the V2 wheel staged in the scan
# workspace by prepare_scan_workspace.sh. Writes <wheel>_output.json into
# <scan_workspace>/wheel/ for extract_wheel_licenses.sh to consume.
#
# Usage:
#   scan_wheel.sh <scan_workspace> <repo_root>
set -euo pipefail

ROOT="${1:?scan workspace required}"
REPO_ROOT="${2:?repository root required}"
cd "$ROOT"

WHEEL=$(find wheels -maxdepth 1 -type f -name '*.whl' -print -quit)
if [ -z "$WHEEL" ]; then
  echo "ERROR: no V2 wheel found" >&2
  exit 1
fi
cp -f "$WHEEL" ./
export VALIDATE_BUILD_SCRIPT=true
export CLONED_PACKAGE=source

# Fetch scancode-toolkit (with retries) into the workspace; the scan script
# installs it into a venv and runs it over every *.whl in the current directory.
bash "$REPO_ROOT/gha-script/scanner-scripts/fetch_scancode_toolkit.sh"
rm -f scancode-toolkit-src.tar.gz
bash "$REPO_ROOT/gha-script/scanner-scripts/scancode_wheel_scan.sh"

mkdir -p wheel
find . -maxdepth 1 -type f -name '*_output.json' -exec mv -f {} wheel/ \;
cp -f "$WHEEL" wheel/
