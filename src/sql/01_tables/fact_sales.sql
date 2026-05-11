CREATE OR REPLACE TABLE {{catalog}}.gold.fact_sales AS
WITH store_date AS (
  SELECT
    s.store_id,
    s.store_format,
    s.brand_concept,
    d.date_key,
    d.is_weekend,
    d.is_holiday,
    d.sale_period,
    d.fiscal_year,
    CAST(
      CASE
        WHEN d.sale_period = 'Festive' THEN 18
        WHEN d.sale_period LIKE 'EOSS%' THEN 14
        ELSE 8
      END
      * CASE WHEN d.is_weekend THEN 1.6 ELSE 1.0 END
      * CASE WHEN d.is_holiday THEN 1.4 ELSE 1.0 END
      * CASE s.store_format WHEN 'LFS' THEN 1.5 WHEN 'EBO' THEN 1.0 ELSE 1.2 END
      * CASE WHEN d.fiscal_year = 2024 THEN 0.85 ELSE 1.0 END
      * (0.7 + (CAST(MOD(ABS(HASH(s.store_id, d.date_key)), 100) AS DOUBLE) / 100.0 * 0.6))
    AS INT) AS txns_today
  FROM {{catalog}}.gold.dim_store s
  CROSS JOIN {{catalog}}.gold.dim_date d
),
exploded AS (
  SELECT
    store_id, store_format, brand_concept, date_key, is_weekend, sale_period, fiscal_year,
    explode(sequence(1, txns_today)) AS txn_seq
  FROM store_date
  WHERE txns_today > 0
),
joined AS (
  SELECT
    e.*,
    CAST(1 + MOD(ABS(HASH(e.store_id, e.date_key, e.txn_seq, 'sku')), 2000) AS BIGINT) AS sku_id,
    CAST(1 + MOD(ABS(HASH(e.store_id, e.date_key, e.txn_seq, 'cust')), 20000) AS BIGINT) AS customer_id,
    CAST(1 + MOD(ABS(HASH(e.store_id, e.txn_seq, 'units')), 4) AS INT) AS units
  FROM exploded e
),
priced AS (
  SELECT
    j.date_key,
    j.store_id,
    j.sku_id,
    j.customer_id,
    j.units,
    j.is_weekend,
    j.sale_period,
    p.list_price_inr,
    p.std_cost_inr,
    CASE
      WHEN j.sale_period = 'Festive' THEN 0.20 + (CAST(MOD(ABS(HASH(j.store_id, j.sku_id, 'disc')), 100) AS DOUBLE) / 100.0 * 0.15)
      WHEN j.sale_period LIKE 'EOSS%' THEN 0.30 + (CAST(MOD(ABS(HASH(j.store_id, j.sku_id, 'disc')), 100) AS DOUBLE) / 100.0 * 0.25)
      WHEN j.is_weekend THEN 0.05 + (CAST(MOD(ABS(HASH(j.store_id, j.sku_id, 'disc')), 100) AS DOUBLE) / 100.0 * 0.10)
      ELSE CAST(MOD(ABS(HASH(j.store_id, j.sku_id, 'disc')), 100) AS DOUBLE) / 100.0 * 0.10
    END AS discount_pct
  FROM joined j
  JOIN {{catalog}}.gold.dim_product p ON p.sku_id = j.sku_id
)
SELECT
  ROW_NUMBER() OVER (ORDER BY date_key, store_id, sku_id) AS sale_id,
  date_key,
  CAST(store_id AS BIGINT) AS store_id,
  CAST(sku_id AS BIGINT) AS sku_id,
  CAST(customer_id AS BIGINT) AS customer_id,
  CAST(units AS INT) AS units,
  ROUND(list_price_inr * units, 2) AS gross_amt,
  ROUND(list_price_inr * units * discount_pct, 2) AS discount_amt,
  ROUND(list_price_inr * units * (1 - discount_pct), 2) AS net_amt_pre_tax,
  ROUND(list_price_inr * units * (1 - discount_pct) * 0.05, 2) AS tax_amt,
  ROUND(list_price_inr * units * (1 - discount_pct) * 1.05, 2) AS net_amt,
  ROUND(std_cost_inr * units, 2) AS cogs_amt,
  ROUND(list_price_inr * units * (1 - discount_pct) - (std_cost_inr * units), 2) AS gross_margin_amt
FROM priced;
