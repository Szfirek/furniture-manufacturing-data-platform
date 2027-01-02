from calendar import monthrange
from datetime import date, datetime, timedelta, timezone

import streamlit as st
from database import check_access, connection
from sqlalchemy import text

BOUNDS = """
    select coalesce(min(first_day), (
               select cast(min(valid_from) as date) from dbt_dev_marts.rpt_product_cost_history
           )) as first_day,
           coalesce(max(last_day), (
               select cast(max(valid_from) as date) from dbt_dev_marts.rpt_product_cost_history
           )) as last_day
    from (
        select min(order_date) as first_day, max(order_date) as last_day
        from dbt_dev_marts.rpt_order_items
        union all
        select min(shipped_date), max(shipped_date)
        from dbt_dev_marts.rpt_shipments
        union all
        select min(production_date), max(production_date)
        from dbt_dev_marts.rpt_capacity_daily
    ) as periods
"""

CATALOG = """
    with options as (
        select product_id, product_name, category_name, 1 as priority, null as observed
        from dbt_dev_marts.rpt_product_catalog
        union all
        select product_id, product_name, category_name, 0 as priority, max(order_date) as observed
        from dbt_dev_marts.rpt_order_items
        group by product_id, product_name, category_name
    ),
    ranked as (
        select product_id, product_name, category_name, priority,
               row_number() over (
                   partition by product_id, category_name
                   order by priority desc, observed desc, product_name
               ) as label_rank
        from options
        where product_name is not null and category_name is not null
    )
    select product_id, product_name, category_name, priority
    from ranked
    where label_rank = 1
    order by priority, category_name, product_name, product_id
"""

SCOPE = """
    with filters as (
        select cast(:category as text) as category, cast(:product as bigint) as product_id
    ),
    selected as (
        select i.order_id, i.order_date, i.category_name, i.product_id, i.product_name,
               i.quantity, i.quantity_from_stock,
               i.quantity_to_produce, i.revenue_after_discount, i.cost_status,
               i.covered_revenue, i.estimated_cost, i.estimated_margin
        from dbt_dev_marts.rpt_order_items i
        cross join filters f
        where (f.category is null or i.category_name = f.category)
          and (f.product_id is null or i.product_id = f.product_id)
    ),
    ordered as (
        select * from selected where order_date between :start_day and :end_day
    )
"""

SHIPMENT_SCOPE = SCOPE + """
    , eligible_shipments as (
        select s.order_id, s.shipped_date, s.required_date, s.shipment_month,
               s.shipment_timing, s.is_on_time, s.delay_days
        from dbt_dev_marts.rpt_shipments s
        where s.shipped_date between :start_day and :end_day
          and exists (select 1 from selected i where i.order_id = s.order_id)
    )
"""

SUMMARY = SHIPMENT_SCOPE + """
    , sales as (
        select count(distinct order_id) as order_count,
               count(*) as line_count,
               sum(quantity) as units,
               sum(quantity_from_stock) as stock_units,
               sum(quantity_to_produce) as production_units,
               sum(revenue_after_discount) as order_value_after_discount,
               sum(covered_revenue) as covered_revenue,
               sum(estimated_cost) as estimated_cost,
               sum(estimated_margin) as estimated_margin,
               count(*) filter (where cost_status = 'covered') as covered_items,
               count(*) filter (where cost_status = 'missing') as no_period,
               count(*) filter (where cost_status = 'incomplete') as incomplete_cost,
               count(*) filter (where cost_status = 'ambiguous') as overlapping_periods,
               round(100.0 * sum(quantity_from_stock) / nullif(sum(quantity), 0), 2) as stock_pct,
               round(100.0 * sum(quantity_to_produce) / nullif(sum(quantity), 0), 2) as production_pct,
               round(100.0 * coalesce(sum(covered_revenue), 0) /
                     nullif(sum(revenue_after_discount), 0), 2) as coverage_pct,
               round(100.0 * sum(estimated_margin) / nullif(sum(covered_revenue), 0), 2) as margin_pct
        from ordered
    ),
    shipping as (
        select count(*) as eligible_orders,
               count(*) filter (where s.is_on_time) as on_time_orders,
               count(*) filter (where s.shipment_timing = 'early') as early_orders,
               count(*) filter (where s.shipment_timing = 'on_deadline') as on_deadline_orders,
               count(*) filter (where s.shipment_timing = 'late') as late_orders,
               round(100.0 * count(*) filter (where s.shipment_timing = 'early')
                     / nullif(count(*), 0), 2) as early_pct,
               round(100.0 * count(*) filter (where s.is_on_time)
                     / nullif(count(*), 0), 2) as on_time_pct,
               round(avg(s.delay_days) filter (where s.shipment_timing = 'late'), 2) as avg_late_days,
               max(s.delay_days) filter (where s.shipment_timing = 'late') as max_late_days
        from eligible_shipments s
    ),
    capacity as (
        select count(*) filter (where available_labor_hours > 0) as working_days,
               count(*) filter (where is_high_load) as high_load_days,
               count(*) filter (where is_over_capacity) as overload_days,
               sum(allocated_labor_hours) filter (where available_labor_hours > 0) as allocated,
               sum(available_labor_hours) filter (where available_labor_hours > 0) as available
        from dbt_dev_marts.rpt_capacity_daily
        where production_date between :start_day and :end_day
    )
    select sales.*, shipping.*, capacity.*,
           round(cast(100.0 * allocated / nullif(available, 0) as numeric), 2) as utilization_pct
    from sales cross join shipping cross join capacity
"""

MONTHLY_SHIPMENTS = """
    select shipment_month as period_start, shipped_orders, early_orders,
           on_deadline_orders, late_orders, avg_late_days
    from dbt_dev_marts.rpt_shipments_monthly
    where shipment_month between :start_day and :end_day
    order by shipment_month
"""

FILTERED_SHIPMENTS = SHIPMENT_SCOPE + """
    select shipment_month as period_start, count(*) as shipped_orders,
           count(*) filter (where shipment_timing = 'early') as early_orders,
           count(*) filter (where shipment_timing = 'on_deadline') as on_deadline_orders,
           count(*) filter (where shipment_timing = 'late') as late_orders,
           round(avg(delay_days) filter (where shipment_timing = 'late'), 2) as avg_late_days
    from eligible_shipments
    group by shipment_month
    order by shipment_month
"""

LATE_SHIPMENTS = SHIPMENT_SCOPE + """
    select order_id, required_date, shipped_date, delay_days
    from eligible_shipments
    where shipment_timing = 'late'
    order by delay_days desc, shipped_date desc, order_id
    limit 20
"""

FULFILLMENT = SCOPE + """
    select cast(date_trunc('month', order_date) as date) as period_start,
           category_name, product_id, product_name,
           sum(quantity) as units,
           sum(quantity_from_stock) as stock_units,
           sum(quantity_to_produce) as production_units,
           count(*) filter (
               where quantity is null or quantity <= 0
                  or quantity_from_stock is null or quantity_from_stock < 0
                  or quantity_to_produce is null or quantity_to_produce < 0
                  or quantity_from_stock + quantity_to_produce <> quantity
           ) as inconsistent_lines
    from ordered
    group by period_start, category_name, product_id, product_name
    order by period_start, category_name, product_name, product_id
"""

MONTHLY_COSTS = """
    with totals as (
        select cast(date_trunc('month', order_date) as date) as period_start, product_id,
               max(product_name) as product_name, max(category_name) as category_name,
               sum(requested_units) as requested_units, sum(matched_units) as matched_units,
               sum(catalog_value) as price, sum(manufacturing_total) as cost,
               sum(estimated_material_total) as materials, sum(estimated_labor_total) as labor,
               count(*) filter (
                   where matched_units > 0 and estimated_labor_total is null
               ) as missing_split
        from dbt_dev_marts.rpt_order_production_costs
        where order_date between :start_day and :end_day
          and (cast(:product as bigint) is null or product_id = :product)
          and (cast(:category as text) is null or category_name = :category)
        group by product_id, cast(date_trunc('month', order_date) as date)
    )
    select period_start, product_id, product_name, category_name, requested_units, matched_units,
           round(1.0 * price / nullif(matched_units, 0), 2) as catalog_price,
           round(1.0 * cost / nullif(matched_units, 0), 2) as unit_manufacturing_cost,
           round(1.0 * (price - cost) / nullif(matched_units, 0), 2) as catalog_margin,
           round(100.0 * (price - cost) / nullif(price, 0), 2) as catalog_margin_pct,
           case when missing_split = 0 then
               round(1.0 * materials / nullif(matched_units, 0), 2) end as material_cost,
           case when missing_split = 0 then
               round(1.0 * labor / nullif(matched_units, 0), 2) end as labor_cost
    from totals
    order by product_id, period_start
"""

COST_HISTORY = """
    select product_id, product_name, category_name, valid_from, valid_to,
           is_cost_complete, catalog_price, material_cost, labor_cost,
           unit_manufacturing_cost, catalog_margin, catalog_margin_pct, material_cost_change,
           valid_from < :history_end and (valid_to is null or valid_to > :start_day) as in_period
    from dbt_dev_marts.rpt_product_cost_history
    where (cast(:product as bigint) is null or product_id = :product)
      and (cast(:category as text) is null or category_name = :category)
    order by product_id, valid_from
"""

CAPACITY_DAYS = """
    select production_date, available_labor_hours, allocated_labor_hours,
           order_labor_hours, stock_labor_hours, unmatched_labor_hours, free_labor_hours,
           utilization_pct, is_high_load, is_over_capacity, load_band
    from dbt_dev_marts.rpt_capacity_daily
    where production_date between :start_day and :end_day
    order by production_date
"""

CATEGORIES = SCOPE + """
    select category_name, count(distinct order_id) as orders, sum(quantity) as units,
           sum(revenue_after_discount) as order_value,
           round(100.0 * coalesce(sum(covered_revenue), 0)
                 / nullif(sum(revenue_after_discount), 0), 2) as coverage_pct,
           round(100.0 * sum(estimated_margin) / nullif(sum(covered_revenue), 0), 2) as margin_pct
    from ordered
    group by category_name
    order by order_value desc, category_name
"""


PREVIOUS = SCOPE + """
    select sum(revenue_after_discount) as order_value,
           round(100.0 * sum(estimated_margin) / nullif(sum(covered_revenue), 0), 2) as margin_pct,
           round(100.0 * coalesce(sum(covered_revenue), 0) /
                 nullif(sum(revenue_after_discount), 0), 2) as coverage_pct,
           (select min(order_date) from dbt_dev_marts.rpt_order_items) as first_order,
           (select max(order_date) from dbt_dev_marts.rpt_order_items) as last_order
    from ordered
"""

MONTHLY_SALES = """
    select order_month as sales_day, category_name, order_value, covered_revenue, estimated_margin
    from dbt_dev_marts.rpt_sales_monthly
    where order_month between :start_day and :end_day
"""

DAILY_SALES = """
    select order_date as sales_day, category_name, order_value, covered_revenue, estimated_margin
    from dbt_dev_marts.rpt_sales_daily
    where order_date between :start_day and :end_day
"""

PRODUCT_SALES = """
    select order_date as sales_day, category_name, revenue_after_discount as order_value,
           covered_revenue, estimated_margin
    from dbt_dev_marts.rpt_order_items
    where order_date between :start_day and :end_day and product_id = :product
"""

TREND = """
    with source_data as ({source}),
    bucketed as (
        select {bucket} as period_start,
               case when cast(:split as boolean) then category_name else 'Total' end as series,
               order_value, covered_revenue, estimated_margin
        from source_data
        where cast(:category as text) is null or category_name = :category
    )
    select period_start, series, sum(order_value) as order_value,
           sum(covered_revenue) as covered_revenue, sum(estimated_margin) as estimated_margin,
           round(100.0 * sum(estimated_margin) / nullif(sum(covered_revenue), 0), 2) as margin_pct,
           round(100.0 * coalesce(sum(covered_revenue), 0)
                 / nullif(sum(order_value), 0), 2) as coverage_pct
    from bucketed
    group by period_start, series
    order by period_start, series
"""


def full_months(start, end):
    return start.day == 1 and end.day == monthrange(end.year, end.month)[1]


def previous_period(start, end):
    previous_end = start - timedelta(days=1)
    if full_months(start, end):
        months = (end.year - start.year) * 12 + end.month - start.month + 1
        year, month = divmod(start.year * 12 + start.month - 1 - months, 12)
        return date(year, month + 1, 1), previous_end
    return previous_end - (end - start), previous_end


def trend_query(start, end, product, monthly):
    source = DAILY_SALES
    if product is not None:
        source = PRODUCT_SALES
    elif monthly and full_months(start, end):
        source = MONTHLY_SALES
    bucket = "cast(date_trunc('month', sales_day) as date)" if monthly else "sales_day"
    return text(TREND.format(source=source, bucket=bucket))


@st.cache_data(ttl=300, max_entries=1, show_spinner=False)
def load_catalog():
    with connection() as conn:
        check_access(conn)
        bounds = conn.execute(text(BOUNDS)).mappings().one()
        products = [dict(row) for row in conn.execute(text(CATALOG)).mappings()]
    return bounds["first_day"], bounds["last_day"], products


@st.cache_data(ttl=300, max_entries=64, show_spinner=False)
def load_dashboard(start_day, end_day, category, product, monthly=True, split=True):
    params = {
        "start_day": start_day,
        "end_day": end_day,
        "category": category,
        "product": product,
    }
    with connection() as conn:
        conn.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY"))
        check_access(conn)
        summary = dict(conn.execute(text(SUMMARY), params).mappings().one())
        shipment_sql = FILTERED_SHIPMENTS
        if category is None and product is None and full_months(start_day, end_day):
            shipment_sql = MONTHLY_SHIPMENTS
        summary["shipment_months"] = [
            dict(row) for row in conn.execute(text(shipment_sql), params).mappings()
        ]
        summary["late_shipments"] = []
        if summary["late_orders"]:
            summary["late_shipments"] = [
                dict(row) for row in conn.execute(text(LATE_SHIPMENTS), params).mappings()
            ]
        summary["fulfillment"] = [
            dict(row) for row in conn.execute(text(FULFILLMENT), params).mappings()
        ]
        summary["monthly_costs"] = [
            dict(row) for row in conn.execute(text(MONTHLY_COSTS), params).mappings()
        ]
        history_params = dict(params, history_end=end_day + timedelta(days=1))
        summary["cost_history"] = [
            dict(row) for row in conn.execute(text(COST_HISTORY), history_params).mappings()
        ]
        summary["capacity_days"] = [
            dict(row) for row in conn.execute(text(CAPACITY_DAYS), params).mappings()
        ]
        categories = [dict(row) for row in conn.execute(text(CATEGORIES), params).mappings()]
        previous_start, previous_end = previous_period(start_day, end_day)
        previous_params = dict(params, start_day=previous_start, end_day=previous_end)
        previous = dict(conn.execute(text(PREVIOUS), previous_params).mappings().one())
        previous.update(start=previous_start, end=previous_end)
        query = trend_query(start_day, end_day, product, monthly)
        trend = [dict(row) for row in conn.execute(query, dict(params, split=split)).mappings()]
    summary["previous"] = previous
    summary["trend"] = trend
    return summary, categories, datetime.now(timezone.utc)


def refresh():
    load_catalog.clear()
    load_dashboard.clear()
