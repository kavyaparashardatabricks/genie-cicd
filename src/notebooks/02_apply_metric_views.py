# Databricks notebook source
# MAGIC %md
# MAGIC # ABFRL — Apply Metric Views
# MAGIC
# MAGIC Reads metric-view SQL files from `src/sql/03_metric_views/`, substitutes catalog/schema vars,
# MAGIC and applies them. Idempotent.

# COMMAND ----------
dbutils.widgets.text("catalog", "abfrl_analytics")
dbutils.widgets.text("views_schema", "views_dev")
dbutils.widgets.text("metric_views_schema", "metric_views_dev")
catalog = dbutils.widgets.get("catalog")
views_schema = dbutils.widgets.get("views_schema")
metric_views_schema = dbutils.widgets.get("metric_views_schema")
print(f"Target: {catalog}.{metric_views_schema} (sourcing from {catalog}.{views_schema})")

# COMMAND ----------
import os

notebook_dir = os.path.dirname(
    dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()
)
sql_dir = f"/Workspace{notebook_dir}/../sql/03_metric_views"
if not os.path.exists(sql_dir):
    sql_dir = os.path.abspath(os.path.join(os.getcwd(), "..", "sql", "03_metric_views"))

ORDERED = [
    "mv_sales.sql",
    "mv_inventory.sql",
    "mv_brand_perf.sql",
]

for f in ORDERED:
    path = os.path.join(sql_dir, f)
    print(f"\n=== {f} ===")
    with open(path) as fh:
        sql = (fh.read()
               .replace("{{catalog}}", catalog)
               .replace("{{views_schema}}", views_schema)
               .replace("{{metric_views_schema}}", metric_views_schema))
    spark.sql(sql)
    print("OK")
