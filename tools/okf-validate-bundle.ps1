#!/usr/bin/env python3
"""macOS-compatible equivalent of okf-validate-bundle.ps1."""

import argparse
import re
import sys
from pathlib import Path


def validate_bundle(bundle_root):
    root = Path(bundle_root)
    errors = []

    if not root.is_dir():
        errors.append(f"BundleRoot not found: {root}")

    log_path = root / "log.md"
    if not log_path.is_file():
        errors.append(f"Missing log.md at bundle root: {log_path}")

    if root.is_dir():
        for directory in sorted(path for path in root.rglob("*") if path.is_dir()):
            if directory.name.lower() == "figures":
                continue
            index_path = directory / "index.md"
            if not index_path.is_file():
                errors.append(f"Missing index.md: {index_path}")

        markdown_files = sorted(
            path for path in root.rglob("*") if path.is_file() and path.suffix.lower() == ".md"
        )
        for file_path in markdown_files:
            if file_path.name.lower() in {"index.md", "log.md"}:
                continue

            content = file_path.read_text(encoding="utf-8-sig")
            match = re.match(r"(?s)^---\s*\r?\n(.*?)\r?\n---\s*\r?\n", content)
            if not match:
                errors.append(f"Missing YAML frontmatter: {file_path}")
                continue

            frontmatter = match.group(1)
            if not re.search(r"(?m)^\s*type\s*:\s*\S+", frontmatter):
                errors.append(f"Frontmatter missing type: {file_path}")
            if not re.search(r"(?m)^\s*title\s*:\s*\S+", frontmatter):
                errors.append(f"Frontmatter missing title: {file_path}")
            if not re.search(r"(?m)^\s*description\s*:\s*\S+", frontmatter):
                errors.append(f"Frontmatter missing description: {file_path}")

    return errors


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("-BundleRoot", required=True)
    args = parser.parse_args()
    errors = validate_bundle(args.BundleRoot)

    if errors:
        print("\n".join(errors))
        sys.exit(1)

    print("OKF bundle validation passed.")


if __name__ == "__main__":
    main()
