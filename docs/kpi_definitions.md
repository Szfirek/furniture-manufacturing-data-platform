# Dashboard KPI definitions

These definitions describe the local furniture manufacturing dashboard. Run the [read-only KPI audit](../checks/bi/kpi_audit.sql) in the PostgreSQL database `furniture_dwh` to establish an unfiltered baseline.

## Executive metrics

| Dashboard label | Business question | Calculation | Date |
|---|---|---|---|
| Order value after discount | How much business did customers place? | Sum `revenue_after_discount` across eligible order lines. | Order date |
| Estimated margin (%) | What share of order value remains after estimated manufacturing costs? | 100 × (covered order value − estimated manufacturing cost) / covered order value. | Order date |
| Total orders | How many distinct orders did customers place? | Count distinct `order_id` after applying filters. | Order date |
| Planned capacity utilization (%) | How heavily is production booked? | 100 × total allocated labor hours / total available labor hours on days with positive capacity. | Production date |
| On-time shipment rate (%) | What proportion of eligible orders shipped by the required date? | 100 × orders shipped on or before the deadline / shipped orders with a known deadline. Count each order once. | Shipment date |
| Stock fulfillment rate (%) | How many ordered units were allocated from stock? | 100 × sum of `quantity_from_stock` / sum of `quantity`. | Order date |

## Eligibility and filters

- Use `dbt_dev_marts.fct_order_items` for orders, shipments and fulfillment. Include rows where `is_cancelled IS FALSE`. Order value includes open orders, excludes shipping charges and already accounts for discounts. It measures demand and may differ from cash collected or recognized revenue.
- Use the historical product name and category when available. If a line predates the first snapshot, use `dbt_dev_marts.rpt_product_catalog` by `product_id` for display labels only. The product filter also includes products with no sales. Keep an **Unknown category** group only when neither source can supply a category. The cost period and historical product key stay unchanged. A product filter includes only matching lines for monetary and quantity measures. Count a matching order once even if multiple lines match. Recompute distinct counts at each level.
- Use `ordered_at` for order date and `shipped_date` for shipments. Include both selected calendar dates. Display the date basis beside each chart.
- Use `dbt_dev_marts.fct_daily_capacity` for the whole factory. Apply only the production date filter. The audit includes the full production calendar, which can extend beyond the order history. Label future dates as planned capacity.
- Recalculate ratios from their totals for the selected period. Round display values at the end. Show **N/A** for an undefined ratio, including a zero denominator.

## Six dashboard charts

| Chart | Breakdown and interpretation |
|---|---|
| Order value trend | Monthly order value by category. Retain the unknown category in the chart. |
| Estimated margin trend | Monthly estimated margin by category. Show the percentage of order value with a usable cost alongside the margin. |
| Factory load | Daily utilization. Flag days strictly above 80% using unrounded hours. Report allocations above capacity separately, including allocations on zero-capacity days. |
| Shipment timeliness | Split eligible orders into early, exactly on time and late. Early uses `shipped_date < required_date`. On time includes equality. This measures dispatch timing. A full OTIF measure also needs evidence of complete fulfillment. |
| Fulfillment mix | Compare units from stock with units assigned to production. Calculate the production share using `quantity_to_produce` and the same denominator as the stock share. |
| Historical product costs | For one product, compare material cost, labor cost, unit manufacturing cost, catalog price and catalog margin across observed periods. Label each period with its effective dates. |

## Cost history and margin

Use `dbt_dev_intermediate.int_product_bom_costs`. For each order line, find the period for the same `product_id` where `valid_from <= ordered_at` and either `ordered_at < valid_to` or `valid_to` is null. The interval start is inclusive and its end is exclusive.

A line is covered only if it matches exactly one period, `is_cost_complete` is true and `unit_manufacturing_cost` is available. Multiply that unit cost by `quantity`. Use the same covered lines for both the revenue and cost terms of the margin. Keep all eligible lines in the overall order value.

**Cost coverage (%)** equals 100 × covered order value / total order value. If only some orders have costs, label the margin as a subset estimate. If no costs are available, show **N/A**. Never fill gaps using zero cost or the latest known price.

**Catalog margin** is the model's per-unit `catalog_margin` at the catalog price. Estimated order margin uses discounted order value. Neither measure includes every business expense.

The product and part snapshots begin when dbt first observes a version. An initial order backfill does not recreate prices from earlier dates. The cost model uses the current bill of materials, processing assumptions and labor rate alongside the observed product and part versions. Treat historical costs as estimates. A single observed material cost is insufficient to show a change.

## Audit checks

- Expect zero `split_errors`, `ambiguous_product_versions`, `overlapping_periods` and `overload_days`. Investigate positive counts before using the affected metric.
- Reconcile `line_count` with `no_period + incomplete_cost + overlapping_periods + covered_items`. Check the first snapshot dates when orders lack a cost period.
- Expect `early_pct <= on_time_pct` and `stock_pct + production_pct` close to 100 when the denominators are positive.
- Treat `high_load_days` as a business signal. A day above 80% can still be within capacity.
- A zero count of `products_with_material_cost_changes` means that no product has two distinct observed complete material costs. Keep the chart in a single-observation or empty state until more history is available.
