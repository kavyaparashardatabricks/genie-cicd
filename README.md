# ABFRL — Genie + CICD Demo

End-to-end demo for ABFRL: gold-layer + views + metric views + AI/BI dashboard + Genie space, promoted dev → prod via DAB and a Genie API deployer.

See [`DESIGN.md`](DESIGN.md) for the full design rationale, open questions, and risks.

---

## What's deployed (dev workspace `dbc-92df50a0-d264`)

- **Catalog**: `abfrl_analytics` (managed location on S3)
- **Schemas**: `gold`, `views_dev`, `metric_views_dev`
- **Gold tables**: `dim_store` (50), `dim_product` (2,000), `dim_customer` (20,000), `dim_date` (729), `fact_sales` (~500k), `fact_inventory_daily` (~46k)
- **Views**: `vw_sales_enriched`, `vw_sales_daily`, `vw_inventory_snapshot`, `vw_brand_daily`
- **Metric views**: `mv_sales`, `mv_inventory`, `mv_brand_perf`
- **Dashboard**: `ABFRL — Sales & Inventory` (2 pages: Sales Pulse, Inventory Health)
- **Genie space**: `ABFRL — Sales & Inventory` with 8 curated questions and 4 example SQL hints

---

## Repo layout

```
.
├── databricks.yml                    # bundle root (dev + prod targets)
├── DESIGN.md                         # full design doc
├── resources/
│   ├── catalog.yml                   # views_{env} and metric_views_{env} schemas
│   ├── jobs.yml                      # apply views + metric views (idempotent)
│   └── dashboards.yml                # Lakeview dashboard binding
├── src/
│   ├── sql/
│   │   ├── 01_tables/                # gold table DDL (dev sample data only)
│   │   ├── 02_views/                 # vw_*.sql with {{catalog}}/{{views_schema}} placeholders
│   │   └── 03_metric_views/          # mv_*.sql with placeholders
│   ├── notebooks/
│   │   ├── 00_load_sample_data.py    # seeds dev gold tables
│   │   ├── 01_apply_views.py         # reads SQL, substitutes vars, runs
│   │   └── 02_apply_metric_views.py
│   └── dashboards/
│       └── sales_inventory.lvdash.json
├── genie/
│   ├── spaces/sales_inventory.json   # exported space, parameterized
│   ├── export_genie.py               # operator workflow: dev → file
│   └── deploy_genie.py               # CI workflow: file → target env (upsert)
└── .github/workflows/
    ├── ci.yml                        # bundle validate + JSON lint on PR
    └── deploy.yml                    # bundle deploy + run job + genie deploy on merge
```

---

## Operator workflow

### Edit in dev, promote to prod

1. **Edit live in dev**: tweak the genie space, dashboard, view DDL, or metric view in the dev workspace.
2. **Export the changed artifacts back into the repo**:
   ```bash
   # Genie space
   python3 genie/export_genie.py \
     --profile abfrl-dev \
     --space-id 01f143877aec1cad8b9d9a5b6e5d2df4 \
     --output genie/spaces/sales_inventory.json \
     --catalog abfrl_analytics \
     --views-schema views_dev \
     --metric-views-schema metric_views_dev

   # Dashboard
   databricks api get /api/2.0/lakeview/dashboards/01f1438730df1818967c8db51cc0c69e \
     --profile abfrl-dev | \
     jq -r '.serialized_dashboard' | jq . > src/dashboards/sales_inventory.lvdash.json
   ```
   View / metric-view DDL changes happen in `src/sql/` directly — no export needed.
3. **Commit + PR**. CI validates the bundle for both targets and lints the genie JSON.
4. **Merge**. The deploy workflow runs `databricks bundle deploy --target prod`, runs the `abfrl_apply_layers` job (which (re)creates views and metric views in `views_prod` / `metric_views_prod`), then upserts the genie space in prod.

### Run locally against dev

```bash
# DAB requires Terraform 1.5.5 by default, or set DATABRICKS_TF_VERSION to your installed version
export DATABRICKS_TF_EXEC_PATH=$(which terraform)
export DATABRICKS_TF_VERSION=$(terraform version -json | jq -r '.terraform_version')

databricks bundle deploy --target dev --profile abfrl-dev
databricks bundle run abfrl_apply_layers --target dev --profile abfrl-dev

python3 genie/deploy_genie.py \
  --profile abfrl-dev \
  --space-file genie/spaces/sales_inventory.json \
  --target dev \
  --warehouse-id 316061a703241b54 \
  --parent-path /Users/kavya.parashar@databricks.com \
  --views-schema views_dev \
  --metric-views-schema metric_views_dev \
  --title-suffix " [DEV]"
```

The genie deployer caches the created `space_id` in `genie/state.dev.json` (or `state.prod.json`) — commit this file so subsequent deploys PATCH the same space instead of creating duplicates. The list endpoint has eventual-consistency, so we don't rely on it for lookup.

---

## Catalog / schema model

| Object | Dev | Prod | Why |
|---|---|---|---|
| Catalog | `abfrl_analytics` | `abfrl_analytics` | Shared across envs (matches the brief) |
| Gold tables | `gold.*` | `gold.*` | Shared — populated by upstream ETL once |
| Views | `views_dev.*` | `views_prod.*` | Per-env so a bad DDL in dev doesn't hit prod |
| Metric views | `metric_views_dev.*` | `metric_views_prod.*` | Same reason |
| Dashboard | per workspace | per workspace | DAB-managed |
| Genie space | per workspace | per workspace | API-deployed |

**This is option 5.4(a) from `DESIGN.md`.** If ABFRL prefers truly shared schemas (option 5.4.b), drop the `_dev`/`_prod` suffixes in `databricks.yml` variables — the rest of the pipeline doesn't change.

---

## CI/CD secrets and vars (GitHub Actions)

Per environment (`dev`, `prod`):

| Secret/Var | Example | Notes |
|---|---|---|
| `DATABRICKS_HOST` | `https://dbc-...cloud.databricks.com` | secret |
| `DATABRICKS_CLIENT_ID` | service principal client id | secret |
| `DATABRICKS_CLIENT_SECRET` | service principal secret | secret |
| `WAREHOUSE_ID` | `316061a703241b54` | secret |
| `GENIE_PARENT_PATH` | `/Workspace/Shared/abfrl` | var |
| `VIEWS_SCHEMA` | `views_prod` | var |
| `METRIC_VIEWS_SCHEMA` | `metric_views_prod` | var |
| `GENIE_TITLE_SUFFIX` | `""` (prod) / `" [DEV]"` (dev) | var |

---

## Known limitations / next steps

- DAB doesn't have a first-class metric-view resource yet — we apply DDL via a notebook task. Swap to native when available.
- The Genie deployer's "find existing space by title" relies on listing all spaces; it can be slow with hundreds of spaces. Pin space IDs per env in a config file once the customer has more spaces.
- Dashboard JSON round-trips can lose minor formatting (axis titles, color scales). Treat the dev workspace as source of truth for visual edits.
- Permissions blocks are not yet defined — add per-env `permissions:` to each resource before sharing externally.
