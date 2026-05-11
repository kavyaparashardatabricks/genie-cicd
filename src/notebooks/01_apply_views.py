# Databricks notebook source
# MAGIC %md
# MAGIC # ABFRL — Apply Views
# MAGIC
# MAGIC Reads SQL files from `src/sql/02_views/`, substitutes `{{catalog}}` and `{{views_schema}}`,
# MAGIC and applies them with `CREATE OR REPLACE VIEW`. Idempotent.

# COMMAND ----------
dbutils.widgets.text("catalog", "abfrl_analytics")
dbutils.widgets.text("views_schema", "views_dev")
catalog = dbutils.widgets.get("catalog")
views_schema = dbutils.widgets.get("views_schema")
print(f"Target: {catalog}.{views_schema}")

# COMMAND ----------
import os

notebook_dir = os.path.dirname(
    dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()
)
sql_dir = f"/Workspace{notebook_dir}/../sql/02_views"
if not os.path.exists(sql_dir):
    sql_dir = os.path.abspath(os.path.join(os.getcwd(), "..", "sql", "02_views"))

# Order matters — vw_brand_daily depends on vw_sales_daily depends on vw_sales_enriched
ORDERED = [
    "vw_sales_enriched.sql",
    "vw_sales_daily.sql",
    "vw_inventory_snapshot.sql",
    "vw_brand_daily.sql",
]

for f in ORDERED:
    path = os.path.join(sql_dir, f)
    print(f"\n=== {f} ===")
    with open(path) as fh:
        sql = (fh.read()
               .replace("{{catalog}}", catalog)
               .replace("{{views_schema}}", views_schema))
    spark.sql(sql)
    print("OK")
