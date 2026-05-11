# Databricks notebook source
# MAGIC %md
# MAGIC # ABFRL — Sample Gold Data Loader (dev only)
# MAGIC
# MAGIC Generates synthetic gold tables in `${catalog}.gold`. Reads no inputs.
# MAGIC Run this once per env that needs sample data; prod typically reads real ETL output.

# COMMAND ----------
dbutils.widgets.text("catalog", "abfrl_analytics")
catalog = dbutils.widgets.get("catalog")
print(f"Loading sample gold data into {catalog}.gold")

# COMMAND ----------
import os, glob

# Resolve SQL directory relative to this notebook
notebook_dir = os.path.dirname(
    dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()
)
# Workspace path -> file system path
sql_dir = f"/Workspace{notebook_dir}/../sql/01_tables"

# Fallback for local bundle deployment layout
if not os.path.exists(sql_dir):
    sql_dir = os.path.abspath(os.path.join(os.getcwd(), "..", "sql", "01_tables"))

print(f"Reading SQL from: {sql_dir}")

# COMMAND ----------
ORDERED = [
    "dim_store.sql",
    "dim_product.sql",
    "dim_customer.sql",
    "dim_date.sql",
    "fact_sales.sql",
    "fact_inventory_daily.sql",
]

for f in ORDERED:
    path = os.path.join(sql_dir, f)
    print(f"\n=== {f} ===")
    with open(path) as fh:
        sql = fh.read().replace("{{catalog}}", catalog)
    spark.sql(sql)
    print(f"OK")

# COMMAND ----------
# Quick verification
for t in ["dim_store", "dim_product", "dim_customer", "dim_date", "fact_sales", "fact_inventory_daily"]:
    n = spark.sql(f"SELECT COUNT(*) AS c FROM {catalog}.gold.{t}").collect()[0]["c"]
    print(f"{t}: {n:,}")
