#!/usr/bin/env python3
"""Deploy a Genie space from a JSON definition file.

- Reads a `genie/spaces/<name>.json` file produced by `export_genie.py`.
- Looks up a previously deployed space ID from `genie/state.<target>.json`.
- If found, PATCH it; otherwise, POST a new one and record the ID.
- Idempotent: safe to re-run.

The state file should be committed to git so subsequent deploys hit the same space.

Usage:
    python deploy_genie.py \\
        --profile abfrl-prod \\
        --space-file genie/spaces/sales_inventory.json \\
        --target prod \\
        --warehouse-id <id> \\
        --parent-path /Workspace/Shared/abfrl \\
        --title-suffix "" \\
        --views-schema views_prod \\
        --metric-views-schema metric_views_prod
"""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path


def db_api(method: str, path: str, profile: str, body: dict | None = None) -> dict:
    cmd = ["databricks", "api", method, path, "--profile", profile]
    if body is not None:
        cmd += ["--json", json.dumps(body)]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"db_api {method} {path} failed: {proc.stderr or proc.stdout}")
    out = proc.stdout.strip()
    return json.loads(out) if out else {}


def db_api_safe(method: str, path: str, profile: str) -> dict | None:
    """Like db_api but returns None on 404 / not found."""
    cmd = ["databricks", "api", method, path, "--profile", profile]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        return None
    out = proc.stdout.strip()
    return json.loads(out) if out else None


def state_path(target: str) -> Path:
    return Path(__file__).parent / f"state.{target}.json"


def load_state(target: str) -> dict:
    p = state_path(target)
    return json.loads(p.read_text()) if p.exists() else {}


def save_state(target: str, state: dict) -> None:
    state_path(target).write_text(json.dumps(state, indent=2) + "\n")


def substitute_vars(spec: dict, substitutions: dict[str, str]) -> dict:
    s = json.dumps(spec)
    for k, v in substitutions.items():
        s = s.replace(f"{{{{{k}}}}}", v)
    return json.loads(s)


def normalize_for_api(spec: dict) -> dict:
    cfg = spec.setdefault("config", {})
    if "sample_questions" in cfg:
        cfg["sample_questions"].sort(key=lambda x: x["id"])
    instr = spec.setdefault("instructions", {})
    if "example_question_sqls" in instr:
        instr["example_question_sqls"].sort(key=lambda x: x["id"])
    if "text_instructions" in instr:
        instr["text_instructions"].sort(key=lambda x: x["id"])
    ds = spec.setdefault("data_sources", {})
    if "tables" in ds:
        ds["tables"].sort(key=lambda x: x["identifier"])
    return spec


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", required=True)
    ap.add_argument("--space-file", required=True)
    ap.add_argument("--target", required=True, help="bundle target (dev/prod) — used as state-file suffix")
    ap.add_argument("--warehouse-id", required=True)
    ap.add_argument("--parent-path", required=True)
    ap.add_argument("--title-suffix", default="")
    ap.add_argument("--catalog", default="abfrl_analytics")
    ap.add_argument("--views-schema", required=True)
    ap.add_argument("--metric-views-schema", required=True)
    args = ap.parse_args()

    raw = json.loads(Path(args.space_file).read_text())
    meta = raw["_meta"]
    spec = raw["serialized_space"]

    spec = substitute_vars(spec, {
        "catalog": args.catalog,
        "views_schema": args.views_schema,
        "metric_views_schema": args.metric_views_schema,
    })
    spec = normalize_for_api(spec)

    title = meta["title"] + args.title_suffix
    state_key = Path(args.space_file).stem  # e.g. "sales_inventory"

    state = load_state(args.target)
    cached_id = state.get(state_key)
    existing_id = None
    if cached_id:
        # Verify cached ID still exists
        if db_api_safe("get", f"/api/2.0/genie/spaces/{cached_id}", args.profile):
            existing_id = cached_id
            print(f"Found cached space_id={cached_id} for {state_key} ({args.target})")
        else:
            print(f"Cached space_id={cached_id} no longer exists; will create fresh")

    payload = {
        "title": title,
        "description": meta.get("description", ""),
        "warehouse_id": args.warehouse_id,
        "serialized_space": json.dumps(spec, indent=2),
    }

    if existing_id:
        print(f"Patching existing space {existing_id} ({title})")
        resp = db_api("patch", f"/api/2.0/genie/spaces/{existing_id}", args.profile, payload)
        space_id = existing_id
    else:
        payload["parent_path"] = args.parent_path
        print(f"Creating new space {title} under {args.parent_path}")
        resp = db_api("post", "/api/2.0/genie/spaces", args.profile, payload)
        space_id = resp.get("space_id")
        state[state_key] = space_id
        save_state(args.target, state)
        print(f"Recorded space_id={space_id} in {state_path(args.target)}")

    print(f"Done. space_id={space_id}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
