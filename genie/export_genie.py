#!/usr/bin/env python3
"""Export an existing Genie space to a JSON file.

Round-trip: dev workspace → JSON → git commit → CI → deploy_genie.py → prod workspace.

Re-parameterizes catalog/schema names to `{{var}}` placeholders so the same file
deploys to dev and prod with different schemas.

Usage:
    python export_genie.py \
        --profile abfrl-dev \
        --space-id 01f143877aec1cad8b9d9a5b6e5d2df4 \
        --output genie/spaces/sales_inventory.json \
        --catalog abfrl_analytics \
        --views-schema views_dev \
        --metric-views-schema metric_views_dev
"""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path


def db_api(method: str, path: str, profile: str) -> dict:
    cmd = ["databricks", "api", method, path, "--profile", profile]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"db_api {method} {path} failed: {proc.stderr}")
    return json.loads(proc.stdout)


def parameterize(spec: dict, replacements: dict[str, str]) -> dict:
    """Replace concrete catalog/schema names with {{var}} placeholders.

    Order matters: do longer replacements first so we don't double-replace.
    """
    s = json.dumps(spec)
    # Sort by length desc to avoid 'abfrl_analytics' being clobbered by 'abfrl'
    for placeholder, concrete in sorted(replacements.items(), key=lambda x: -len(x[1])):
        s = s.replace(concrete, f"{{{{{placeholder}}}}}")
    return json.loads(s)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", required=True)
    ap.add_argument("--space-id", required=True)
    ap.add_argument("--output", required=True)
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--views-schema", required=True)
    ap.add_argument("--metric-views-schema", required=True)
    args = ap.parse_args()

    resp = db_api("get", f"/api/2.0/genie/spaces/{args.space_id}?include_serialized_space=true", args.profile)
    spec = json.loads(resp["serialized_space"])

    # Parameterize: replace concrete env-specific names with placeholders.
    # Note: catalog is shared, but parameterizing it lets you swap it for testing.
    spec = parameterize(spec, {
        "metric_views_schema": args.metric_views_schema,
        "views_schema": args.views_schema,
        "catalog": args.catalog,
    })

    # Strip env-specific title suffix (e.g. " [DEV]") if present
    title = re.sub(r"\s*\[(DEV|PROD|STG)\]\s*$", "", resp.get("title", ""))

    out = {
        "_meta": {
            "title": title,
            "description": resp.get("description", ""),
        },
        "serialized_space": spec,
    }

    Path(args.output).parent.mkdir(parents=True, exist_ok=True)
    Path(args.output).write_text(json.dumps(out, indent=2))
    print(f"Wrote {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
