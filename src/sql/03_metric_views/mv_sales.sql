CREATE OR REPLACE VIEW {{catalog}}.{{metric_views_schema}}.mv_sales WITH METRICS
LANGUAGE YAML
COMMENT 'Sales metrics — net sales, units, ASP, discount %, gross margin %, LFL growth.'
AS $$
version: 0.1
source: {{catalog}}.{{views_schema}}.vw_sales_enriched
dimensions:
  - name: Date
    expr: date_key
  - name: Fiscal Year
    expr: fiscal_year_label
  - name: Fiscal Quarter
    expr: fiscal_qtr
  - name: Calendar Month
    expr: month_name
  - name: Sale Period
    expr: sale_period
  - name: Region
    expr: region
  - name: Store Format
    expr: store_format
  - name: Store Name
    expr: store_name
  - name: Store City
    expr: store_city
  - name: Brand
    expr: brand
  - name: Category
    expr: category
  - name: Subcategory
    expr: subcategory
  - name: Price Band
    expr: price_band
  - name: Season
    expr: season
  - name: Customer Segment
    expr: customer_segment
  - name: Loyalty Tier
    expr: loyalty_tier
measures:
  - name: Net Sales
    expr: SUM(net_amt)
  - name: Gross Sales
    expr: SUM(gross_amt)
  - name: Discount Amount
    expr: SUM(discount_amt)
  - name: Discount %
    expr: SUM(discount_amt) / NULLIF(SUM(gross_amt), 0) * 100
  - name: Units Sold
    expr: SUM(units)
  - name: Transactions
    expr: COUNT(DISTINCT sale_id)
  - name: Unique Customers
    expr: COUNT(DISTINCT customer_id)
  - name: ASP
    expr: SUM(net_amt) / NULLIF(SUM(units), 0)
  - name: Basket Size
    expr: SUM(net_amt) / NULLIF(COUNT(DISTINCT sale_id), 0)
  - name: Gross Margin
    expr: SUM(gross_margin_amt)
  - name: Gross Margin %
    expr: SUM(gross_margin_amt) / NULLIF(SUM(net_amt_pre_tax), 0) * 100
$$;
