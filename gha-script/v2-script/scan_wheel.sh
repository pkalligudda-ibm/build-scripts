#!/usr/bin/env bash
# scan_wheel.sh — Run ScanCode, Grype, and Syft scans on the V2 wheel staged in the scan
# workspace by prepare_scan_workspace.sh. Writes output JSONs into
# <scan_workspace>/wheel/ for downstream processing.
#
# Usage:
#   scan_wheel.sh <scan_workspace> <repo_root>
set -euo pipefail

ROOT="${1:?scan workspace required}"
REPO_ROOT="${2:?repository root required}"
cd "$ROOT"

WHEEL=$(find wheels -maxdepth 1 -type f -name '*.whl' -print -quit 2>/dev/null || true)
if [ -z "$WHEEL" ]; then
  WHEEL=$(find . -maxdepth 2 -type f -name '*.whl' -print -quit 2>/dev/null || true)
fi

if [ -z "$WHEEL" ]; then
  echo "ERROR: no V2 wheel found in $ROOT" >&2
  exit 1
fi
cp -f "$WHEEL" ./
export VALIDATE_BUILD_SCRIPT=true
export CLONED_PACKAGE=source

# 1. ScanCode License Scan
echo "============================================================"
echo "  Running ScanCode License Scan on wheel"
echo "============================================================"
bash "$REPO_ROOT/gha-script/scanner-scripts/fetch_scancode_toolkit.sh"
rm -f scancode-toolkit-src.tar.gz
bash "$REPO_ROOT/gha-script/scanner-scripts/scancode_wheel_scan.sh"

# 2. Grype Vulnerability Scan
echo "============================================================"
echo "  Running Grype Scan on wheel"
echo "============================================================"
if ! command -v grype &>/dev/null; then
  echo "Installing grype..."
  GRYPE_VERSION=$(curl -s https://api.github.com/repos/anchore/grype/releases/latest | grep -Po '"tag_name": "\K.*?(?=")' || echo "")
  if [ -n "$GRYPE_VERSION" ]; then
    wget -q "https://github.com/anchore/grype/releases/download/${GRYPE_VERSION}/grype_${GRYPE_VERSION#v}_linux_ppc64le.tar.gz" -O grype.tar.gz || true
    if [ -f grype.tar.gz ]; then
      tar -xzf grype.tar.gz grype 2>/dev/null || true
      if [ -f grype ]; then
        chmod +x grype
        sudo mv grype /usr/local/bin/
      fi
      rm -f grype.tar.gz
    fi
  fi
fi
if command -v grype &>/dev/null; then
  for whl in *.whl; do
    [ -f "$whl" ] || continue
    base_name=$(basename "${whl%.whl}")
    extract_dir="${base_name}_extract"
    unzip -q "$whl" -d "$extract_dir"
    grype "$extract_dir" -o json | jq . > "${base_name}_grype_output.json" 2>/dev/null || grype "$extract_dir" -o json > "${base_name}_grype_output.json" 2>/dev/null || true
    rm -rf "$extract_dir"
  done
else
  echo "Warning: grype not available; skipping grype scan."
fi

# 3. Syft SBOM Scan
echo "============================================================"
echo "  Running Syft Scan on wheel"
echo "============================================================"
if ! command -v syft &>/dev/null; then
  echo "Installing syft..."
  SYFT_VERSION=$(curl -s https://api.github.com/repos/anchore/syft/releases/latest | grep -Po '"tag_name": "\K.*?(?=")' || echo "")
  if [ -n "$SYFT_VERSION" ]; then
    wget -q "https://github.com/anchore/syft/releases/download/${SYFT_VERSION}/syft_${SYFT_VERSION#v}_linux_ppc64le.tar.gz" -O syft.tar.gz || true
    if [ -f syft.tar.gz ]; then
      tar -xzf syft.tar.gz syft 2>/dev/null || true
      if [ -f syft ]; then
        chmod +x syft
        sudo mv syft /usr/local/bin/
      fi
      rm -f syft.tar.gz
    fi
  fi
fi
if command -v syft &>/dev/null; then
  for whl in *.whl; do
    [ -f "$whl" ] || continue
    base_name=$(basename "${whl%.whl}")
    syft -q -o json "$whl" > "${base_name}_syft_output.json" 2>/dev/null || syft -q "$whl" -o json > "${base_name}_syft_output.json" 2>/dev/null || true
  done
else
  echo "Warning: syft not available; skipping syft scan."
fi

mkdir -p wheel
find . -maxdepth 1 -type f -name '*_output.json' -exec mv -f {} wheel/ \;
cp -f "$WHEEL" wheel/

sudo chown -R "$(id -u):$(id -g)" "$ROOT" 2>/dev/null || true
sudo chmod -R u+rwX,go+rX "$ROOT" 2>/dev/null || true
