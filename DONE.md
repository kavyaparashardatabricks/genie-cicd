# ABFRL Demo — What's Done

End-to-end demo built and deployed across two workspaces, with CICD scaffold ready in this repo.

For the *why* behind decisions, see [`DESIGN.md`](DESIGN.md).
For the *how* (operator workflow, secrets, commands), see [`README.md`](README.md).

---

## 1. Workspaces & Shared Metastore

| | Dev | Prod |
|---|---|---|
| Workspace | `dbc-92df50a0-d264` | `dbc-c239765c-77be` |
| Workspace name | (one-env dev) | `oneenv-kavya-parashar-abfrl-envprod-aps1` |
| Profile | `abfrl-dev` | `abfrl-prod` |
| Warehouse | `316061a703241b54` (Serverless Starter) | `0fc83c45b7042fc6` (Serverless Starter) |
| Metastore | `b3b557e7-6b9b-46ce-9ea7-5405c91f65c9` | **same** |

Same metastore = catalog truly shared (not just same name).

---

## 2. Unity Catalog

**Catalog:** `abfrl_analytics` — managed location `s3://oneenv-kparashar-renewpower-aps1-catalog/abfrl_analytics`

**Schemas:**
| Schema | Purpose | Lifecycle |
|---|---|---|
| `gold` | Raw gold tables — facts and dims | Shared, populated once (in dev), read by both envs |
| `views_dev` / `views_prod` | Reusable views over gold | Per-env, owned by DAB |
| `metric_views_dev` / `metric_views_prod` | Metric views consumed by Genie + BI | Per-env, owned by DAB |

This is option 5.4(a) from `DESIGN.md` — shared catalog, env-split schemas. Protects prod from a bad DDL deployed in dev.

### Gold tables (`abfrl_analytics.gold`)

| Table | Rows | Notes |
|---|---|---|
| `dim_store` | 50 | 5 brand concepts × 10 cities × 4 regions × 3 formats (EBO/MBO/LFS) |
| `dim_product` | 2,000 | 5 brands × 6 categories × 12 subcategories × 4 price bands × 4 seasons |
| `dim_customer` | 20,000 | New/Repeat/Loyalist/VIP, with loyalty tier and city |
| `dim_date` | 729 | 2024-05-01 → 2026-04-29, fiscal year (Apr–Mar), holidays, sale periods |
| `fact_sales` | 499,774 | ~₹281.9 Cr total net sales over 2 years, with seasonality, weekend lift, festive multiplier |
| `fact_inventory_daily` | 45,882 | Weekly Monday snapshots over the latest ~60 days |

Sanity check (FY25-26): **₹151.7 Cr net sales, 676,759 units, ASP ₹2,241, GM 29.2%.** Identical numbers from both dev and prod (validates shared `gold`).

### Views (`abfrl_analytics.views_{env}`)

- `vw_sales_enriched` — `fact_sales` joined to all dims, plus `gross_margin_amt`
- `vw_sales_daily` — daily store × brand × category aggregation
- `vw_inventory_snapshot` — latest snapshot per store × sku, with 28-day sales for cover-days calc
- `vw_brand_daily` — brand-level rollup with prior-year self-join for YoY

### Metric views (`abfrl_analytics.metric_views_{env}`)

| Metric view | Source | Measures | Dimensions |
|---|---|---|---|
| `mv_sales` | `vw_sales_enriched` | Net Sales, Gross Sales, Discount %, Units Sold, Transactions, Unique Customers, ASP, Basket Size, Gross Margin, Gross Margin %, Discount Amount | 17 (date, fiscal year/qtr, region, store format, store, brand, category, subcategory, price band, season, segment, loyalty tier, sale period, etc.) |
| `mv_inventory` | `vw_inventory_snapshot` | On Hand Units/Value, On Order, In Transit, Total Position, Units Sold 28d, Avg Stock Cover Days, Sell Through %, SKU Locations, Stockout Risk Locations | 9 (snapshot date, store, region, format, brand, category, subcategory, season, computed Stock Status) |
| `mv_brand_perf` | `vw_brand_daily` | Net Sales, Units Sold, Gross Margin, Net Sales PY, YoY Growth % | 3 (date, fiscal year, brand) |

---

## 3. AI/BI Dashboards

Two-page dashboard `ABFRL — Sales & Inventory` deployed in both envs.

**Page 1 — Sales Pulse:** KPI cards (Net Sales / Units / ASP / Discount % / Gross Margin %), brand performance bar, daily sales trend with FY-over-FY overlay, top 20 stores table.

**Page 2 — Inventory Health:** Stock status mix pie, brand × category cover-days heatmap, stockout-risk drill-down table.

All widgets bind to metric views — same definitions Genie sees.

| Env | Dashboard ID | URL |
|---|---|---|
| Dev (manual seed) | `01f1438730df1818967c8db51cc0c69e` | [open](https://dbc-92df50a0-d264.cloud.databricks.com/dashboardsv3/01f1438730df1818967c8db51cc0c69e/published) |
| Dev (DAB-deployed) | `01f1438923e11633969d5573e4feec03` | [open](https://dbc-92df50a0-d264.cloud.databricks.com/dashboardsv3/01f1438923e11633969d5573e4feec03/published) |
| Prod (DAB-deployed) | `01f1438a8b59166aabff5476ff3cf36b` | [open](https://dbc-c239765c-77be.cloud.databricks.com/dashboardsv3/01f1438a8b59166aabff5476ff3cf36b/published) |

---

## 4. Genie Spaces

Curated space `ABFRL — Sales & Inventory` deployed in both envs. Trusted assets: 3 metric views + 3 underlying views. 8 sample questions, 4 example SQL hints, full domain instructions (fiscal calendar, brand hierarchy, default measures, LFL definition, stockout-risk semantics).

| Env | Title | Space ID | URL |
|---|---|---|---|
| Dev | `ABFRL — Sales & Inventory [DEV]` | `01f1438ad944115885a1b93dac9f81d6` | [open](https://dbc-92df50a0-d264.cloud.databricks.com/genie/rooms/01f1438ad944115885a1b93dac9f81d6) |
| Prod | `ABFRL — Sales & Inventory` | `01f1438ad4d719268e2c80dc144885a7` | [open](https://dbc-c239765c-77be.cloud.databricks.com/genie/rooms/01f1438ad4d719268e2c80dc144885a7) |

---

## 5. CICD — what's in this repo

```
abfrl/cicd/
├── databricks.yml                  # bundle root with dev + prod targets, both fully populated
├── DESIGN.md                       # design rationale, open questions
├── README.md                       # operator workflow + GitHub Actions secrets
├── DONE.md                         # this file — current state
├── resources/
│   ├── catalog.yml                 # views_{env} + metric_views_{env} schemas
│   ├── jobs.yml                    # 1 job, 4 tasks (branch_load → load_sample_data → apply_views → apply_metric_views)
│   └── dashboards.yml              # Lakeview dashboard binding
├── src/
│   ├── sql/
│   │   ├── 01_tables/              # 6 gold table DDL files, parameterized with {{catalog}}
│   │   ├── 02_views/               # 4 view DDL files, parameterized with {{catalog}}/{{views_schema}}
│   │   └── 03_metric_views/        # 3 metric view DDL files
│   ├── notebooks/
│   │   ├── 00_load_sample_data.py  # reads SQL files, substitutes vars, runs gold table DDL (dev only)
│   │   ├── 01_apply_views.py       # same pattern for views
│   │   └── 02_apply_metric_views.py
│   └── dashboards/
│       └── sales_inventory.lvdash.json
├── genie/
│   ├── spaces/sales_inventory.json # exported space, parameterized with {{catalog}}/{{views_schema}}/{{metric_views_schema}}
│   ├── export_genie.py             # operator workflow: workspace → JSON
│   ├── deploy_genie.py             # CI workflow: JSON → workspace, idempotent via state cache
│   ├── state.dev.json              # cached space_id for dev (commit this)
│   └── state.prod.json             # cached space_id for prod (commit this)
└── .github/workflows/
    ├── ci.yml                      # bundle validate + JSON lint on PR
    └── deploy.yml                  # bundle deploy + run job + genie deploy + commit state file
```

### What deploys vs. what's manually managed

| Artifact | Tool | Idempotent? |
|---|---|---|
| Catalog | Manual (platform team) | n/a |
| Gold tables | Notebook `00_load_sample_data.py`, run only when `load_sample_data=true` parameter | Yes (CREATE OR REPLACE) |
| Schemas | DAB `resources.schemas` | Yes |
| Views | Notebook `01_apply_views.py` | Yes (CREATE OR REPLACE VIEW) |
| Metric views | Notebook `02_apply_metric_views.py` | Yes (CREATE OR REPLACE VIEW WITH METRICS) |
| Dashboard | DAB `resources.dashboards` | Yes |
| Job | DAB `resources.jobs` | Yes |
| Genie space | Custom `deploy_genie.py` (REST API + state cache) | Yes |

---

## 6. Verified Today

Both envs went through full deploy + run cycle:

```bash
# Dev
databricks bundle deploy --target dev --profile abfrl-dev          # ✅ deployed
databricks bundle run abfrl_apply_layers --target dev              # ✅ views + metric views applied
python3 genie/deploy_genie.py --target dev ...                     # ✅ space created, state.dev.json written

# Prod
databricks bundle deploy --target prod --profile abfrl-prod        # ✅ deployed
databricks bundle run abfrl_apply_layers --target prod             # ✅ views + metric views applied
python3 genie/deploy_genie.py --target prod ...                    # ✅ space created, state.prod.json written
```

Idempotency verified: re-running the genie deployer on the same `state.<target>.json` PATCHes the existing space instead of creating duplicates.

---

## 7. Issues Hit and Resolved

| Issue | Resolution |
|---|---|
| DAB CLI's bundled Terraform GPG key expired (`unable to verify checksums signature: openpgp: key expired`) | Workaround: `export DATABRICKS_TF_EXEC_PATH=$(which terraform); export DATABRICKS_TF_VERSION=$(terraform version -json \| jq -r .terraform_version)` |
| `databricks.yml` profile had trailing-space header `[abfrl-dev ]` | Removed the space |
| Default Storage prevented bare `CREATE CATALOG` | Used `MANAGED LOCATION` pointing at an existing external location |
| `RAND(seed)` in synthetic data fails — seed must be foldable | Replaced with `MOD(ABS(HASH(...)), N)` for deterministic pseudo-randomness |
| Genie create rejected `instructions.example_question_sqls` not sorted by id | Added normalization step in deployer |
| Genie create rejected sample questions when stored under `benchmarks.questions` (requires answers) | Moved to `config.sample_questions` (no answers required) |
| Genie list endpoint default `page_size=1` and is eventually consistent → idempotency broke | Switched deployer to state-file cache (`genie/state.<target>.json`) instead of list-based lookup |
| `mode: production` requires explicit `workspace.root_path` | Added `root_path: /Workspace/Users/.../.bundle/${bundle.name}/${bundle.target}` |
| Pre-existing prod schemas (created manually before bundle) caused DAB to fail with "schema already exists" | Dropped the empty schemas, let DAB own them |

---

## 8. What's Still Open

- **GitHub Actions secrets/vars** — `databricks.yml` and the workflows reference these but the actual CI repo isn't set up yet. List in `README.md` section "CI/CD secrets and vars".
- **Service principal for prod** — `databricks.yml` has a commented-out `run_as` block. Uncomment and fill once a SP is created.
- **Permissions blocks** — none of the resources have explicit `permissions:` yet. Add per-env groups before sharing externally.
- **Customer confirmation** — open questions #1–#7 in `DESIGN.md` (especially: schema isolation strategy, catalog ownership, git host).
- **Real ABFRL schema** — synthetic data is balanced across all brands by construction. When ABFRL shares their actual fact/dim schema, swap in a more realistic distribution.
