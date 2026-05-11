CREATE OR REPLACE TABLE {{catalog}}.gold.dim_customer AS
WITH base AS (
  SELECT id AS customer_id FROM (SELECT explode(sequence(1, 20000)) AS id)
)
SELECT
  CAST(customer_id AS BIGINT) AS customer_id,
  CONCAT('CUST-', LPAD(CAST(customer_id AS STRING), 7, '0')) AS customer_code,
  CASE MOD(customer_id, 4)
    WHEN 0 THEN 'New'
    WHEN 1 THEN 'Repeat'
    WHEN 2 THEN 'Loyalist'
    ELSE 'VIP'
  END AS segment,
  CASE
    WHEN MOD(customer_id, 100) < 60 THEN 'None'
    WHEN MOD(customer_id, 100) < 85 THEN 'Silver'
    WHEN MOD(customer_id, 100) < 97 THEN 'Gold'
    ELSE 'Platinum'
  END AS loyalty_tier,
  CASE MOD(customer_id, 10)
    WHEN 0 THEN 'Mumbai' WHEN 1 THEN 'Delhi' WHEN 2 THEN 'Bengaluru'
    WHEN 3 THEN 'Chennai' WHEN 4 THEN 'Hyderabad' WHEN 5 THEN 'Kolkata'
    WHEN 6 THEN 'Pune' WHEN 7 THEN 'Ahmedabad' WHEN 8 THEN 'Jaipur'
    ELSE 'Lucknow'
  END AS city,
  CASE
    WHEN MOD(customer_id, 100) < 20 THEN '18-25'
    WHEN MOD(customer_id, 100) < 50 THEN '26-35'
    WHEN MOD(customer_id, 100) < 75 THEN '36-45'
    WHEN MOD(customer_id, 100) < 90 THEN '46-55'
    ELSE '56+'
  END AS age_band,
  CASE MOD(customer_id, 2) WHEN 0 THEN 'M' ELSE 'F' END AS gender,
  DATE_ADD(DATE'2020-01-01', CAST(MOD(customer_id * 7, 1800) AS INT)) AS first_purchase_date
FROM base;
