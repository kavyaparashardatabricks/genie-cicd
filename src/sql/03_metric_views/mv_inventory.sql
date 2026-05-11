CREATE OR REPLACE VIEW {{catalog}}.{{metric_views_schema}}.mv_inventory WITH METRICS
LANGUAGE YAML
COMMENT 'Inventory health — on-hand value, stock cover days, sell-through, aging.'
AS $$
version: 0.1
source: {{catalog}}.{{views_schema}}.vw_inventory_snapshot
dimensions:
  - name: Snapshot Date
    expr: snapshot_date
  - name: Store Name
    expr: store_name
  - name: Region
    expr: region
  - name: Store Format
    expr: store_format
  - name: Brand
    expr: brand
  - name: Category
    expr: category
  - name: Subcategory
    expr: subcategory
  - name: Season
    expr: season
  - name: Stock Status
    expr: |
      CASE
        WHEN stock_cover_days IS NULL THEN 'No Sales'
        WHEN stock_cover_days < 7 THEN 'Stockout Risk'
        WHEN stock_cover_days < 21 THEN 'Healthy'
        WHEN stock_cover_days < 60 THEN 'Slow'
        ELSE 'Aged'
      END
measures:
  - name: On Hand Units
    expr: SUM(on_hand_units)
  - name: On Hand Value
    expr: SUM(on_hand_value_inr)
  - name: On Order Units
    expr: SUM(on_order_units)
  - name: In Transit Units
    expr: SUM(in_transit_units)
  - name: Total Position Units
    expr: SUM(total_position_units)
  - name: Units Sold 28d
    expr: SUM(units_sold_28d)
  - name: Avg Stock Cover Days
    expr: AVG(stock_cover_days)
  - name: Sell Through %
    expr: SUM(units_sold_28d) / NULLIF(SUM(units_sold_28d) + SUM(on_hand_units), 0) * 100
  - name: SKU Locations
    expr: COUNT(*)
  - name: Stockout Risk Locations
    expr: SUM(CASE WHEN stock_cover_days < 7 THEN 1 ELSE 0 END)
$$;
