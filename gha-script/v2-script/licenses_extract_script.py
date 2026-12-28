"""
extract_licenses.py
-------------------
Standalone script that reads a ScanCode JSON output file and extracts
license information using the same logic as WheelProcessor.run_scancode().

Usage:
    python3 extract_licenses.py <scancode_output.json>

Arguments:
    scancode_output.json   Path to the ScanCode JSON file (--json-pp output).

Output (plain text to stdout):
    MIT, Apache-2.0, BSD-3-Clause
"""

import argparse
import json
import re
import sys


def extract_licenses(scancode_output: dict) -> str:
    """
    Parse a ScanCode JSON output dict and return a comma-separated string
    of sorted SPDX license identifiers.
    """
    if not isinstance(scancode_output, dict):
        raise TypeError(
            f"Expected a dict for scancode_output, got {type(scancode_output).__name__}."
        )

    licenses: set = set()

    try:
        def collect_detections(value: object) -> list:
            if isinstance(value, dict):
                detections = value.get("license_detections", [])
                result = list(detections) if isinstance(detections, list) else []
                for nested in value.values():
                    result.extend(collect_detections(nested))
                return result
            if isinstance(value, list):
                result = []
                for nested in value:
                    result.extend(collect_detections(nested))
                return result
            return []

        for detection in collect_detections(scancode_output):
            if not isinstance(detection, dict):
                continue

            expression = detection.get("license_expression_spdx")
            if expression and isinstance(expression, str) and expression.strip():
                split_lics = re.sub(r"[()]", "", expression).split(" AND ")
                for lic in split_lics:
                    lic = lic.strip()
                    if lic and "LicenseRef-scancode" not in lic:
                        licenses.add(lic)

    except Exception as exc:
        raise RuntimeError(
            f"Unexpected error while processing license detections: {exc}"
        ) from exc

    return ", ".join(sorted(licenses))


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Extract licenses from a ScanCode JSON output file."
    )
    parser.add_argument(
        "scancode_json",
        help="Path to the ScanCode --json-pp output file.",
    )
    args = parser.parse_args()

    try:
        with open(args.scancode_json, "r", encoding="utf-8") as fh:
            scancode_output = json.load(fh)
    except FileNotFoundError:
        print(f"Error: file not found: {args.scancode_json}", file=sys.stderr)
        sys.exit(1)
    except PermissionError:
        print(f"Error: permission denied reading file: {args.scancode_json}", file=sys.stderr)
        sys.exit(1)
    except json.JSONDecodeError as exc:
        print(f"Error: failed to parse JSON: {exc}", file=sys.stderr)
        sys.exit(1)
    except OSError as exc:
        print(f"Error: could not open file: {exc}", file=sys.stderr)
        sys.exit(1)

    try:
        result = extract_licenses(scancode_output)
    except TypeError as exc:
        print(f"Error: invalid input type — {exc}", file=sys.stderr)
        sys.exit(1)
    except ValueError as exc:
        print(f"Error: invalid ScanCode JSON structure — {exc}", file=sys.stderr)
        sys.exit(1)
    except RuntimeError as exc:
        print(f"Error: processing failed — {exc}", file=sys.stderr)
        sys.exit(1)

    print(result)


if __name__ == "__main__":
    main()
