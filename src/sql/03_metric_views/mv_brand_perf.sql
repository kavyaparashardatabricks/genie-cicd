CREATE OR REPLACE VIEW {{catalog}}.{{metric_views_schema}}.mv_brand_perf WITH METRICS
LANGUAGE YAML
COMMENT 'Brand performance — share, WoW/YoY growth, momentum.'
AS $$
version: 0.1
source: {{catalog}}.{{views_schema}}.vw_brand_daily
dimensions:
  - name: Date
    expr: date_key
  - name: Fiscal Year
    expr: fiscal_year_label
  - name: Brand
    expr: brand
measures:
  - name: Net Sales
    expr: SUM(net_sales)
  - name: Units Sold
    expr: SUM(units_sold)
  - name: Gross Margin
    expr: SUM(gross_margin)
  - name: Net Sales PY
    expr: SUM(net_sales_py)
  - name: YoY Growth %
    expr: (SUM(net_sales) - SUM(net_sales_py)) / NULLIF(SUM(net_sales_py), 0) * 100
$$;
