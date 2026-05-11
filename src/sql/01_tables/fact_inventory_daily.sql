CREATE OR REPLACE TABLE {{catalog}}.gold.fact_inventory_daily AS
WITH snapshot_dates AS (
  SELECT date_key
  FROM {{catalog}}.gold.dim_date
  WHERE date_key BETWEEN DATE'2026-03-01' AND DATE'2026-04-29'
    AND DAYOFWEEK(date_key) = 2  -- Mondays
),
store_sku AS (
  -- Each store carries ~100 SKUs (deterministic subset)
  SELECT s.store_id, p.sku_id
  FROM {{catalog}}.gold.dim_store s
  CROSS JOIN {{catalog}}.gold.dim_product p
  WHERE MOD(ABS(HASH(s.store_id, p.sku_id)), 20) = 0  -- ~5% sampling -> ~100/store
),
joined AS (
  SELECT
    sd.date_key,
    ss.store_id,
    ss.sku_id,
    -- Base on-hand 5-50 units, lower as date approaches now
    CAST(GREATEST(0,
      30
      + MOD(ABS(HASH(ss.store_id, ss.sku_id)), 25)
      - DATEDIFF(sd.date_key, DATE'2026-03-01') / 5
    ) AS INT) AS on_hand_units,
    CAST(MOD(ABS(HASH(ss.store_id, ss.sku_id, 'oo')), 12) AS INT) AS on_order_units,
    CAST(MOD(ABS(HASH(ss.store_id, ss.sku_id, 'it')), 8) AS INT) AS in_transit_units
  FROM snapshot_dates sd
  CROSS JOIN store_sku ss
)
SELECT
  date_key,
  CAST(store_id AS BIGINT) AS store_id,
  CAST(sku_id AS BIGINT) AS sku_id,
  on_hand_units,
  on_order_units,
  in_transit_units,
  on_hand_units + on_order_units + in_transit_units AS total_position_units
FROM joined;
