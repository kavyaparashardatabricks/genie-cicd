CREATE OR REPLACE VIEW {{catalog}}.{{views_schema}}.vw_brand_daily AS
WITH base AS (
  SELECT
    date_key,
    fiscal_year,
    fiscal_year_label,
    brand,
    SUM(units_sold) AS units_sold,
    SUM(net_sales) AS net_sales,
    SUM(gross_margin) AS gross_margin
  FROM {{catalog}}.{{views_schema}}.vw_sales_daily
  GROUP BY date_key, fiscal_year, fiscal_year_label, brand
)
SELECT
  b.date_key,
  b.fiscal_year,
  b.fiscal_year_label,
  b.brand,
  b.units_sold,
  b.net_sales,
  b.gross_margin,
  py.net_sales AS net_sales_py,
  CASE
    WHEN py.net_sales > 0
    THEN (b.net_sales - py.net_sales) / py.net_sales * 100
    ELSE NULL
  END AS yoy_growth_pct
FROM base b
LEFT JOIN base py
  ON py.brand = b.brand
  AND py.date_key = ADD_MONTHS(b.date_key, -12);
