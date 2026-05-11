CREATE OR REPLACE TABLE {{catalog}}.gold.dim_product AS
WITH base AS (
  SELECT id AS sku_id FROM (SELECT explode(sequence(1, 2000)) AS id)
)
SELECT
  CAST(sku_id AS BIGINT) AS sku_id,
  CONCAT('SKU-', LPAD(CAST(sku_id AS STRING), 6, '0')) AS sku_code,
  CASE MOD(sku_id, 5)
    WHEN 0 THEN 'Pantaloons'
    WHEN 1 THEN 'Allen Solly'
    WHEN 2 THEN 'Van Heusen'
    WHEN 3 THEN 'Louis Philippe'
    ELSE 'Peter England'
  END AS brand,
  CASE MOD(sku_id, 6)
    WHEN 0 THEN 'Mens Apparel'
    WHEN 1 THEN 'Womens Apparel'
    WHEN 2 THEN 'Kids Apparel'
    WHEN 3 THEN 'Footwear'
    WHEN 4 THEN 'Accessories'
    ELSE 'Innerwear'
  END AS category,
  CASE MOD(sku_id, 12)
    WHEN 0 THEN 'Shirts' WHEN 1 THEN 'T-Shirts' WHEN 2 THEN 'Trousers'
    WHEN 3 THEN 'Jeans' WHEN 4 THEN 'Kurtas' WHEN 5 THEN 'Sarees'
    WHEN 6 THEN 'Dresses' WHEN 7 THEN 'Tops' WHEN 8 THEN 'Sneakers'
    WHEN 9 THEN 'Formal Shoes' WHEN 10 THEN 'Belts' ELSE 'Wallets'
  END AS subcategory,
  CASE
    WHEN MOD(sku_id, 4) = 0 THEN 'Value'
    WHEN MOD(sku_id, 4) = 1 THEN 'Mid'
    WHEN MOD(sku_id, 4) = 2 THEN 'Premium'
    ELSE 'Luxury'
  END AS price_band,
  CASE MOD(sku_id, 4)
    WHEN 0 THEN 'SS25' WHEN 1 THEN 'AW24' WHEN 2 THEN 'SS24' ELSE 'AW25'
  END AS season,
  ROUND(500 + (MOD(sku_id * 137, 4500)), 0) AS list_price_inr,
  ROUND((500 + (MOD(sku_id * 137, 4500))) * 0.55, 0) AS std_cost_inr
FROM base;
