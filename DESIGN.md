# ABFRL Genie + CICD Demo — Design

**Customer:** Aditya Birla Fashion and Retail Ltd. (ABFRL)
**Goal:** Show ABFRL how to (a) stand up a Genie-space-driven analytics workspace on top of their gold-layer + views + metric-views pattern, and (b) promote everything from dev → prod via DAB + Genie API + Git, with the catalog shared and per-workspace artifacts recreated.

---

## 1. ABFRL's Pattern (what we're modeling)

- **Gold tables** in Unity Catalog — curated, business-ready facts and dimensions.
- **Views** built on gold — joins, filters, business logic (the reusable semantic surface).
- **Metric views** built on views — measures + dimensions defined as a UC-governed semantic layer; this is what Genie and BI consume.
- **Genie spaces** per use case (Sales, Inventory, Merch, Supply Chain, etc.), each scoped to a curated set of metric views + views.
- **AI/BI Dashboards** alongside Genie for the canonical KPI views.

Why this pattern works for them:
- One definition of "Net Sales" / "Sell-Through" / "Like-for-Like" across Genie, dashboards, and BI.
- Metric views give Genie the semantic context (measures, dimensions, joins, descriptions) that materially improves NL → SQL accuracy.
- Views layer absorbs business logic so metric views stay clean and fact-table-like.

---

## 2. Demo Use Case — Sales & Inventory Performance

One vertical, kept tight. Covers the two most common Genie questions in retail (How are we selling? What's stock health?), exercises facts + slowly-changing dims, and produces a dashboard people want.

### 2.1 Gold tables (`abfrl_analytics.gold`)

| Table | Grain | Notes |
|---|---|---|
| `dim_store` | store_id | region, format (EBO/MBO/LFS), brand_concept, city |
| `dim_product` | sku_id | brand, category, subcategory, price_band, season |
| `dim_customer` | customer_id | segment, loyalty_tier, city, age_band |
| `dim_date` | date_key | fiscal_year, fiscal_qtr, week, is_holiday |
| `fact_sales` | date × store × sku × customer | units, gross_amt, discount_amt, net_amt, tax_amt |
| `fact_inventory_daily` | date × store × sku | on_hand_units, on_order_units, in_transit_units |

Sample data: ~6 months across ~50 stores × ~2k SKUs × ~20k customers (< 50M rows total — keep warehouses snappy).

### 2.2 Views (`abfrl_analytics.views`)

- `vw_sales_enriched` — `fact_sales` joined to all dims, plus derived `gross_margin_amt`.
- `vw_sales_daily` — daily store × brand × category aggregation.
- `vw_inventory_snapshot` — latest inventory snapshot per store × sku.
- `vw_brand_daily` — brand-level rollup with prior-year/prior-week joins.

These are deliberately "dumb" — encapsulate joins and obvious calcs, no measure definitions.

### 2.3 Metric views (`abfrl_analytics.metric_views`)

- `mv_sales` — source: `vw_sales_enriched`
  - Measures: `net_sales`, `units_sold`, `asp`, `discount_pct`, `gross_margin_pct`, `lfl_growth_pct`
  - Dimensions: store, region, brand, category, fiscal_period, customer_segment
- `mv_inventory` — source: `vw_inventory_snapshot` + `vw_sales_daily`
  - Measures: `on_hand_value`, `stock_cover_days`, `sell_through_pct`, `aging_30d_pct`
  - Dimensions: store, brand, category, season
- `mv_brand_perf` — source: `vw_brand_daily`
  - Measures: `brand_share_pct`, `wow_growth_pct`, `yoy_growth_pct`

### 2.4 AI/BI Dashboard

Single dashboard, two pages:

**Page 1 — Sales Pulse**
- KPI cards: Net Sales MTD, YoY %, Units, ASP, Discount %
- Brand performance bar (top 10 brands)
- Sales trend line (current vs prior year)
- Top 20 stores table

**Page 2 — Inventory Health**
- Stock cover days by category (heatmap)
- Sell-through % distribution
- Aging inventory (>30d) by brand
- Stockout risk (cover < 7 days) drill-down

All widgets bind to metric views — same definitions Genie sees.

### 2.5 Genie Space

**Name:** `Sales & Inventory — ABFRL`

**Trusted assets:** `mv_sales`, `mv_inventory`, `mv_brand_perf`, plus underlying views for join hints.

**Instructions:**
- Fiscal calendar (April–March) and how to interpret "this quarter".
- Brand hierarchy (Pantaloons / Allen Solly / Van Heusen / Louis Philippe / Peter England) and how brand_concept rolls up.
- Default to net_sales unless gross is asked.
- LFL only includes stores open in both periods.
- Surface stock cover < 7 days as "stockout risk".

**Curated questions:**
- "Net sales last week by brand"
- "Top 10 stores by net sales this month"
- "Which categories have stock cover < 7 days?"
- "LFL growth by region for the last quarter"
- "ASP trend for Allen Solly over the last 6 weeks"

---

## 3. CICD Architecture

### 3.1 Repo layout

```
abfrl-genie-cicd/
├── databricks.yml                    # bundle root, defines targets
├── resources/
│   ├── catalog.yml                   # schemas + grants
│   ├── jobs.yml                      # data refresh + view/metric-view create job
│   └── dashboards.yml                # dashboard resource refs
├── src/
│   ├── sql/
│   │   ├── 01_tables/                # gold table DDL (dev only)
│   │   ├── 02_views/                 # CREATE OR REPLACE VIEW
│   │   └── 03_metric_views/          # metric view DDL
│   ├── notebooks/
│   │   └── 00_load_sample_data.py
│   └── dashboards/
│       └── sales_inventory.lvdash.json
├── genie/
│   ├── spaces/
│   │   └── sales_inventory.yml       # exported genie space, parameterized
│   ├── deploy_genie.py               # CI uses this — Genie REST API
│   └── export_genie.py               # operator pulls dev space → yaml
├── .github/workflows/
│   ├── ci.yml                        # bundle validate + lint on PR
│   └── deploy.yml                    # bundle deploy + genie deploy on merge
└── README.md
```

### 3.2 `databricks.yml` targets

```yaml
bundle:
  name: abfrl-analytics

variables:
  catalog: { default: abfrl_analytics }
  views_schema: {}
  metric_views_schema: {}
  warehouse_id: {}
  genie_space_name: {}

targets:
  dev:
    workspace: { host: https://<dev>.cloud.databricks.com }
    variables:
      views_schema: views_dev
      metric_views_schema: metric_views_dev
      warehouse_id: <dev-warehouse>
      genie_space_name: "Sales & Inventory — ABFRL [DEV]"
    mode: development

  prod:
    workspace: { host: https://<prod>.cloud.databricks.com }
    variables:
      views_schema: views_prod
      metric_views_schema: metric_views_prod
      warehouse_id: <prod-warehouse>
      genie_space_name: "Sales & Inventory — ABFRL"
    mode: production
    run_as: { service_principal_name: <sp-id> }

include: [resources/*.yml]
```

### 3.3 What DAB owns vs. Genie deployer

| Artifact | Tool | Why |
|---|---|---|
| Catalog + schemas | DAB or platform-team-managed | Catalog shared; schemas split by env (3.5) |
| Gold tables | One-time job in dev only; prod reads shared catalog | Data is shared |
| Sample data load | DAB job (dev target only) | Don't reload in prod |
| Views | DAB job runs `CREATE OR REPLACE VIEW` SQL | Idempotent |
| Metric views | Same job, runs metric view DDL | DAB has no first-class metric_view resource yet |
| Dashboard | DAB `resources.dashboards` (`.lvdash.json`) | Native |
| Jobs | DAB `resources.jobs` | Native |
| **Genie space** | **Python deployer using Genie REST API** | DAB doesn't fully manage Genie spaces yet |
| Permissions | DAB `permissions` block per resource | Per-env groups |

### 3.4 Genie deployer

**`genie/export_genie.py`** — operator runs after editing dev space:
- `GET /api/2.0/genie/spaces/{id}` → dump to `genie/spaces/sales_inventory.yml`
- Parameterize workspace-specific bits → variables
- Strip ephemeral fields (last_updated, owner_id)

**`genie/deploy_genie.py`** — CI runs on deploy:
- Read YAML, substitute vars for target env
- Upsert by name (PATCH if exists, POST if not)
- Re-apply trusted assets, instructions, example questions
- Idempotent

Swap to native DAB Genie resources when they ship; keep the YAML.

### 3.5 Shared-catalog handling

Brief says shared catalog, other resources recreated per env. Risk: if views and metric views also live in a single shared schema, a bad DDL deployed via "dev" hits prod immediately.

**Recommended: one shared catalog (`abfrl_analytics`), split schemas per env:**
- `gold` — single, shared (data layer, refreshed by ETL)
- `views_dev` / `views_prod`
- `metric_views_dev` / `metric_views_prod`

Genie spaces in each env point to their env's schemas. Promotion = deploy SQL to the prod schema. Matches the "shared catalog" ask while preserving env isolation.

If ABFRL is OK with dev = prod for the data layer (no isolation), drop the `_dev` / `_prod` split and keep single schemas. Confirm with them before building.

### 3.6 Promotion flow

1. Analyst/SA edits genie space, dashboard, or views in dev workspace.
2. Run export scripts (`genie/export_genie.py`, dashboard JSON export).
3. Commit → PR.
4. CI: `databricks bundle validate` for both targets, SQL lint, genie YAML validate.
5. Merge to main → GitHub Action runs `databricks bundle deploy --target prod` then `python genie/deploy_genie.py --target prod`.
6. Prod workspace: views/metric views reapplied (idempotent), dashboard published, genie space upserted.

---

## 4. Plan

### Demo build (one workspace, manual)
- Provision UC catalog `abfrl_analytics` and schemas. Grant SELECT to demo group.
- Run `00_load_sample_data.py` to populate gold tables.
- Run `02_views/*.sql` and `03_metric_views/*.sql`.
- Import dashboard JSON, publish.
- Create Genie space, add trusted assets, paste instructions, add example questions, test 3–5 questions live.
- Capture screenshots / Loom for the customer-facing deck.

### CICD build
- Author `databricks.yml` + `resources/*.yml` with dev/prod targets.
- Move SQL to `src/sql/`, dashboard to `.lvdash.json`, data load to notebook.
- `databricks bundle deploy --target dev` rebuilds the demo from scratch in a clean schema — verify.
- Write `export_genie.py` and `deploy_genie.py`. Round-trip a space dev → yaml → dev.
- Wire GitHub Actions `ci.yml` and `deploy.yml`.
- Promote a small change (add a measure to `mv_sales`) dev → main → prod end-to-end.
- Document operator workflow in `README.md`.

---

## 5. Open Questions for ABFRL

1. **Schema isolation** — OK with shared catalog + `*_dev` / `*_prod` schemas (recommended), or do they want truly shared schemas across envs?
2. **Catalog ownership** — platform team manages, or deploy via DAB?
3. **Git host** — GitHub, Azure DevOps, or Databricks-Repos with workflow triggers?
4. **CI auth** — service principal (preferred) vs PAT?
5. **Genie space count** — demo does one; deployer should generalize to N. How many use cases eventually?
6. **Real schema** — do we have a sample of their actual fact/dim schema to mirror, or proceed with synthetic?
7. **BI tooling** — AI/BI Dashboards only, or Power BI / Tableau also in the loop?

---

## 6. Risks & Watch-outs

- **Genie API surface is evolving.** Pin API version in `deploy_genie.py`, keep deployer thin.
- **Metric view DDL syntax** is newer — confirm runtime version compatibility on their warehouses before the demo.
- **`.lvdash.json` round-tripping** can lose minor formatting — treat dev workspace as source of truth for visual edits, re-export.
- **Permissions drift** — apply `permissions` blocks per env in DAB; without it, prod inherits dev groups.
- **Idempotency** — every SQL we deploy must be `CREATE OR REPLACE` or `IF NOT EXISTS`. Genie deployer must upsert by name.
