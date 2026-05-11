CREATE OR REPLACE VIEW {{catalog}}.{{views_schema}}.vw_inventory_snapshot AS
WITH latest AS (
  SELECT MAX(date_key) AS max_date FROM {{catalog}}.gold.fact_inventory_daily
),
snap AS (
  SELECT inv.*
  FROM {{catalog}}.gold.fact_inventory_daily inv
  JOIN latest l ON inv.date_key = l.max_date
),
recent_sales AS (
  SELECT
    store_id, sku_id,
    SUM(units) / 28.0 AS avg_daily_units_sold,
    SUM(units) AS units_sold_28d
  FROM {{catalog}}.gold.fact_sales
  WHERE date_key >= DATE_SUB(CURRENT_DATE(), 28)
  GROUP BY store_id, sku_id
)
SELECT
  s.date_key AS snapshot_date,
  s.store_id,
  st.store_code,
  st.store_name,
  st.region,
  st.store_format,
  s.sku_id,
  p.sku_code,
  p.brand,
  p.category,
  p.subcategory,
  p.season,
  p.list_price_inr,
  s.on_hand_units,
  s.on_order_units,
  s.in_transit_units,
  s.total_position_units,
  COALESCE(rs.units_sold_28d, 0) AS units_sold_28d,
  COALESCE(rs.avg_daily_units_sold, 0) AS avg_daily_units_sold,
  CASE
    WHEN COALESCE(rs.avg_daily_units_sold, 0) = 0 THEN NULL
    ELSE s.on_hand_units / rs.avg_daily_units_sold
  END AS stock_cover_days,
  s.on_hand_units * p.list_price_inr AS on_hand_value_inr
FROM snap s
JOIN {{catalog}}.gold.dim_store st ON s.store_id = st.store_id
JOIN {{catalog}}.gold.dim_product p ON s.sku_id = p.sku_id
LEFT JOIN recent_sales rs ON rs.store_id = s.store_id AND rs.sku_id = s.sku_id;
