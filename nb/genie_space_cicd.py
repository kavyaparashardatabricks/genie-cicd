# Databricks notebook source
# MAGIC %md
# MAGIC # Genie Space CI/CD Pipeline
# MAGIC
# MAGIC Export and deploy Genie spaces using REST APIs with UC Volumes as the artifact store.
# MAGIC
# MAGIC **Actions:**
# MAGIC - `extract_only` — Export a space to a JSON artifact in a UC Volume
# MAGIC - `deploy_new` — Read artifact from Volume → create a new space
# MAGIC - `update_existing` — Read artifact from Volume → update an existing space
# MAGIC
# MAGIC **CI/CD Flow:**
# MAGIC ```
# MAGIC [Source Workspace] --extract--> [UC Volume JSON] --deploy--> [Target Workspace]
# MAGIC ```
# MAGIC
# MAGIC **API Reference:** [Genie API](https://docs.databricks.com/api/workspace/genie)

# COMMAND ----------

# MAGIC %md
# MAGIC ## Configuration

# COMMAND ----------

dbutils.widgets.dropdown("action", "extract_only", ["extract_only", "deploy_new", "update_existing"], "Action")
dbutils.widgets.text("volume_path", "/Volumes/mehul_demo_catalog/procurement_spend/genie/exports", "UC Volume Path (artifact store)")

# Extract params
dbutils.widgets.text("source_space_id", "", "Source Genie Space ID (for extract)")

# Deploy params
dbutils.widgets.text("artifact_file", "", "Artifact filename to deploy (blank = auto-detect latest)")
dbutils.widgets.text("target_host", "", "Target Workspace Host (blank = same workspace)")
dbutils.widgets.text("target_token", "", "Target PAT (blank = same auth)")
dbutils.widgets.text("target_warehouse_id", "", "Target SQL Warehouse ID")
dbutils.widgets.text("target_parent_path", "/Workspace/Shared/Genie Spaces", "Target Parent Path (workspace dir)")
dbutils.widgets.text("target_space_id", "", "Target Space ID (for update_existing)")

# COMMAND ----------

# MAGIC %md
# MAGIC ## Initialize

# COMMAND ----------

import json
import os
import glob
from datetime import datetime
from databricks.sdk import WorkspaceClient

source_client = WorkspaceClient()

action = dbutils.widgets.get("action")
volume_path = dbutils.widgets.get("volume_path").rstrip("/")

source_space_id = dbutils.widgets.get("source_space_id").strip()
artifact_file = dbutils.widgets.get("artifact_file").strip()

target_host = dbutils.widgets.get("target_host").strip()
target_token = dbutils.widgets.get("target_token").strip()
target_warehouse_id = dbutils.widgets.get("target_warehouse_id").strip()
target_parent_path = dbutils.widgets.get("target_parent_path").strip()
target_space_id = dbutils.widgets.get("target_space_id").strip()

if target_host and target_token:
    target_client = WorkspaceClient(host=target_host, token=target_token)
else:
    target_client = source_client

print(f"Action      : {action}")
print(f"Volume path : {volume_path}")
print(f"Source ws   : {source_client.config.host}")
print(f"Target ws   : {target_client.config.host}")

# COMMAND ----------

# MAGIC %md
# MAGIC ## Helper Functions

# COMMAND ----------

def extract_genie_space(client, space_id):
    """GET /api/2.0/genie/spaces/{space_id}?include_serialized_space=true"""
    return client.api_client.do(
        "GET",
        f"/api/2.0/genie/spaces/{space_id}",
        query={"include_serialized_space": "true"},
    )


def create_genie_space(client, payload):
    """POST /api/2.0/genie/spaces"""
    return client.api_client.do("POST", "/api/2.0/genie/spaces", body=payload)


def update_genie_space(client, space_id, payload):
    """PATCH /api/2.0/genie/spaces/{space_id}"""
    return client.api_client.do("PATCH", f"/api/2.0/genie/spaces/{space_id}", body=payload)


def list_genie_spaces(client):
    """GET /api/2.0/genie/spaces"""
    return client.api_client.do("GET", "/api/2.0/genie/spaces")


def delete_genie_space(client, space_id):
    """DELETE /api/2.0/genie/spaces/{space_id}"""
    client.api_client.do("DELETE", f"/api/2.0/genie/spaces/{space_id}")
    print(f"Deleted space: {space_id}")


def ensure_workspace_dir(client, path):
    """Create a workspace directory if it doesn't exist."""
    ws_path = path.replace("/Workspace", "", 1) if path.startswith("/Workspace") else path
    try:
        client.api_client.do("POST", "/api/2.0/workspace/mkdirs", body={"path": ws_path})
    except Exception as e:
        print(f"Warning: could not create {ws_path}: {e}")


def save_artifact(volume_path, artifact):
    """Save artifact JSON to UC Volume (timestamped + latest pointer)."""
    safe_title = artifact["title"].replace(" ", "_").lower()
    timestamp = artifact["exported_at"]

    os.makedirs(volume_path, exist_ok=True)

    versioned_path = f"{volume_path}/{safe_title}_{timestamp}.json"
    with open(versioned_path, "w") as f:
        json.dump(artifact, f, indent=2)
    print(f"Saved: {versioned_path}")

    latest_path = f"{volume_path}/{safe_title}_latest.json"
    with open(latest_path, "w") as f:
        json.dump(artifact, f, indent=2)
    print(f"Latest: {latest_path}")
    return versioned_path


def load_artifact(volume_path, artifact_file=""):
    """Load artifact JSON from UC Volume. Auto-detects *_latest.json if no filename given."""
    if artifact_file:
        fpath = artifact_file if artifact_file.startswith("/") else f"{volume_path}/{artifact_file}"
    else:
        # Find the most recent *_latest.json
        latest_files = sorted(glob.glob(f"{volume_path}/*_latest.json"))
        assert latest_files, f"No *_latest.json files found in {volume_path}"
        fpath = latest_files[-1]
        print(f"Auto-detected: {fpath}")

    with open(fpath, "r") as f:
        artifact = json.load(f)
    print(f"Loaded artifact: {artifact['title']} (exported {artifact['exported_at']})")
    return artifact

# COMMAND ----------

# MAGIC %md
# MAGIC ---
# MAGIC ## Extract (export space → Volume)

# COMMAND ----------

if action == "extract_only":
    assert source_space_id, "source_space_id is required for extract_only"

    space_data = extract_genie_space(source_client, source_space_id)

    print(f"Space Title : {space_data.get('title')}")
    print(f"Space ID    : {space_data.get('space_id')}")
    print(f"Warehouse   : {space_data.get('warehouse_id')}")

    serialized_space = space_data.get("serialized_space")
    assert serialized_space, "serialized_space is empty — ensure the space has content"
    print(f"Serialized  : {len(serialized_space)} chars")

    artifact = {
        "exported_at": datetime.utcnow().strftime("%Y%m%dT%H%M%SZ"),
        "source_host": str(source_client.config.host),
        "source_space_id": source_space_id,
        "title": space_data.get("title"),
        "description": space_data.get("description"),
        "serialized_space": serialized_space,
    }

    saved_path = save_artifact(volume_path, artifact)
    dbutils.notebook.exit(json.dumps({"status": "extracted", "artifact": saved_path}))

# COMMAND ----------

# MAGIC %md
# MAGIC ## Deploy New (Volume → new space)

# COMMAND ----------

if action == "deploy_new":
    assert target_warehouse_id, "target_warehouse_id is required for deploy_new"

    artifact = load_artifact(volume_path, artifact_file)

    # Ensure workspace parent directory exists
    ensure_workspace_dir(target_client, target_parent_path)

    create_payload = {
        "title": artifact["title"],
        "description": artifact.get("description", ""),
        "warehouse_id": target_warehouse_id,
        "parent_path": target_parent_path,
        "serialized_space": artifact["serialized_space"],
    }

    result = create_genie_space(target_client, create_payload)
    new_space_id = result.get("space_id")
    print(f"Created space : {new_space_id}")
    print(f"URL           : {target_client.config.host}/genie/rooms/{new_space_id}")
    dbutils.notebook.exit(json.dumps({"status": "deployed_new", "space_id": new_space_id}))

# COMMAND ----------

# MAGIC %md
# MAGIC ## Update Existing (Volume → existing space)

# COMMAND ----------

if action == "update_existing":
    assert target_space_id, "target_space_id is required for update_existing"

    artifact = load_artifact(volume_path, artifact_file)

    update_payload = {
        "title": artifact["title"],
        "description": artifact.get("description", ""),
        "serialized_space": artifact["serialized_space"],
    }
    if target_warehouse_id:
        update_payload["warehouse_id"] = target_warehouse_id

    result = update_genie_space(target_client, target_space_id, update_payload)
    print(f"Updated space : {target_space_id}")
    print(f"URL           : {target_client.config.host}/genie/rooms/{target_space_id}")
    dbutils.notebook.exit(json.dumps({"status": "updated", "space_id": target_space_id}))

# COMMAND ----------

# MAGIC %md
# MAGIC ---
# MAGIC ## Utilities (run manually)

# COMMAND ----------

# MAGIC %md
# MAGIC ### List artifacts in Volume

# COMMAND ----------

# for f in sorted(os.listdir(volume_path)):
#     size = os.path.getsize(f"{volume_path}/{f}")
#     print(f"  {f}  ({size:,} bytes)")

# COMMAND ----------

# MAGIC %md
# MAGIC ### List all Genie spaces

# COMMAND ----------

# spaces = list_genie_spaces(source_client)
# for s in spaces.get("spaces", []):
#     print(f"{s['space_id']}  |  {s.get('title', 'Untitled')}")

# COMMAND ----------

# MAGIC %md
# MAGIC ### Delete a Genie space

# COMMAND ----------

# delete_genie_space(source_client, "<SPACE_ID>")

# COMMAND ----------

# MAGIC %md
# MAGIC ---
# MAGIC ## CI/CD Integration
# MAGIC
# MAGIC **Databricks Workflow (2-task job):**
# MAGIC ```
# MAGIC Job: genie_space_promotion
# MAGIC   Task 1 — Extract:
# MAGIC     notebook: genie_space_cicd
# MAGIC     params:  action=extract_only, source_space_id=<id>, volume_path=/Volumes/catalog/schema/vol/exports
# MAGIC
# MAGIC   Task 2 — Deploy:
# MAGIC     notebook: genie_space_cicd
# MAGIC     params:  action=deploy_new, volume_path=/Volumes/catalog/schema/vol/exports,
# MAGIC              target_warehouse_id=<id>, target_host=<url>, target_token=<pat>
# MAGIC ```
# MAGIC
# MAGIC **Cross-workspace flow:**
# MAGIC 1. Extract job saves `*_latest.json` to a shared UC Volume
# MAGIC 2. Deploy job on the target workspace reads that JSON and creates/updates the space
# MAGIC 3. The Volume is the single source of truth — version-controlled by timestamp