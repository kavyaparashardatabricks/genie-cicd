CREATE OR REPLACE TABLE {{catalog}}.gold.dim_date AS
WITH base AS (
  SELECT explode(sequence(DATE'2024-05-01', DATE'2026-04-29', INTERVAL 1 DAY)) AS date_key
)
SELECT
  date_key,
  YEAR(date_key) AS calendar_year,
  MONTH(date_key) AS calendar_month,
  DATE_FORMAT(date_key, 'MMMM') AS month_name,
  QUARTER(date_key) AS calendar_qtr,
  CASE
    WHEN MONTH(date_key) >= 4 THEN YEAR(date_key)
    ELSE YEAR(date_key) - 1
  END AS fiscal_year,
  CASE
    WHEN MONTH(date_key) >= 4 THEN
      CONCAT('FY', SUBSTR(CAST(YEAR(date_key) AS STRING), 3, 2), '-',
             SUBSTR(CAST(YEAR(date_key) + 1 AS STRING), 3, 2))
    ELSE
      CONCAT('FY', SUBSTR(CAST(YEAR(date_key) - 1 AS STRING), 3, 2), '-',
             SUBSTR(CAST(YEAR(date_key) AS STRING), 3, 2))
  END AS fiscal_year_label,
  CASE
    WHEN MONTH(date_key) BETWEEN 4 AND 6 THEN 1
    WHEN MONTH(date_key) BETWEEN 7 AND 9 THEN 2
    WHEN MONTH(date_key) BETWEEN 10 AND 12 THEN 3
    ELSE 4
  END AS fiscal_qtr,
  WEEKOFYEAR(date_key) AS week_of_year,
  DAYOFWEEK(date_key) AS day_of_week,
  DATE_FORMAT(date_key, 'EEEE') AS day_name,
  CASE
    WHEN DAYOFWEEK(date_key) IN (1, 7) THEN TRUE
    ELSE FALSE
  END AS is_weekend,
  CASE
    WHEN date_key IN (
      DATE'2024-08-15', DATE'2024-10-02', DATE'2024-10-31', DATE'2024-11-01',
      DATE'2024-12-25', DATE'2025-01-26', DATE'2025-03-14',
      DATE'2025-08-15', DATE'2025-10-02', DATE'2025-10-20', DATE'2025-10-21',
      DATE'2025-12-25', DATE'2026-01-26', DATE'2026-03-04'
    ) THEN TRUE
    ELSE FALSE
  END AS is_holiday,
  CASE
    WHEN MONTH(date_key) = 10 OR (MONTH(date_key) = 11 AND DAY(date_key) <= 5) THEN 'Festive'
    WHEN MONTH(date_key) IN (6, 7) THEN 'EOSS-Summer'
    WHEN MONTH(date_key) IN (1) THEN 'EOSS-Winter'
    ELSE 'Regular'
  END AS sale_period
FROM base;
