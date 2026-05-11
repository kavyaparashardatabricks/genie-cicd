CREATE OR REPLACE TABLE {{catalog}}.gold.dim_store AS
WITH base AS (
  SELECT id AS store_id FROM (SELECT explode(sequence(1, 50)) AS id)
)
SELECT
  CAST(store_id AS BIGINT) AS store_id,
  CONCAT('STR-', LPAD(CAST(store_id AS STRING), 4, '0')) AS store_code,
  CASE MOD(store_id, 5)
    WHEN 0 THEN 'Pantaloons'
    WHEN 1 THEN 'Allen Solly'
    WHEN 2 THEN 'Van Heusen'
    WHEN 3 THEN 'Louis Philippe'
    ELSE 'Peter England'
  END AS brand_concept,
  CASE MOD(store_id, 4)
    WHEN 0 THEN 'North'
    WHEN 1 THEN 'South'
    WHEN 2 THEN 'East'
    ELSE 'West'
  END AS region,
  CASE MOD(store_id, 3)
    WHEN 0 THEN 'EBO'
    WHEN 1 THEN 'MBO'
    ELSE 'LFS'
  END AS store_format,
  CASE MOD(store_id, 10)
    WHEN 0 THEN 'Mumbai' WHEN 1 THEN 'Delhi' WHEN 2 THEN 'Bengaluru'
    WHEN 3 THEN 'Chennai' WHEN 4 THEN 'Hyderabad' WHEN 5 THEN 'Kolkata'
    WHEN 6 THEN 'Pune' WHEN 7 THEN 'Ahmedabad' WHEN 8 THEN 'Jaipur'
    ELSE 'Lucknow'
  END AS city,
  CONCAT(
    CASE MOD(store_id, 5)
      WHEN 0 THEN 'Pantaloons' WHEN 1 THEN 'Allen Solly' WHEN 2 THEN 'Van Heusen'
      WHEN 3 THEN 'Louis Philippe' ELSE 'Peter England'
    END,
    ' - ',
    CASE MOD(store_id, 10)
      WHEN 0 THEN 'Mumbai' WHEN 1 THEN 'Delhi' WHEN 2 THEN 'Bengaluru'
      WHEN 3 THEN 'Chennai' WHEN 4 THEN 'Hyderabad' WHEN 5 THEN 'Kolkata'
      WHEN 6 THEN 'Pune' WHEN 7 THEN 'Ahmedabad' WHEN 8 THEN 'Jaipur'
      ELSE 'Lucknow'
    END
  ) AS store_name,
  DATE_ADD(DATE'2020-01-01', CAST(MOD(store_id * 37, 1500) AS INT)) AS opened_date
FROM base;
