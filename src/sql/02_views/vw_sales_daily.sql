CREATE OR REPLACE VIEW {{catalog}}.{{views_schema}}.vw_sales_daily AS
SELECT
  date_key,
  fiscal_year,
  fiscal_year_label,
  fiscal_qtr,
  store_id,
  store_name,
  region,
  store_format,
  brand,
  category,
  COUNT(DISTINCT sale_id) AS txn_count,
  COUNT(DISTINCT customer_id) AS unique_customers,
  SUM(units) AS units_sold,
  SUM(gross_amt) AS gross_sales,
  SUM(discount_amt) AS discount_amt,
  SUM(net_amt) AS net_sales,
  SUM(cogs_amt) AS cogs,
  SUM(gross_margin_amt) AS gross_margin
FROM {{catalog}}.{{views_schema}}.vw_sales_enriched
GROUP BY ALL;
