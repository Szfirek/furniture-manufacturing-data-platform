from datetime import datetime, timezone

import streamlit as st
from database import check_access, connection
from sqlalchemy import text

BOUNDS = """
    select min(first_day) as first_day, max(last_day) as last_day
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
    select category_name, product_id, max(product_name) as product_name
    from dbt_dev_marts.rpt_order_items
    group by category_name, product_id
    order by category_name, product_id
"""

SCOPE = """
    with filters as (
        select cast(:category as text) as category, cast(:product as bigint) as product_id
    ),
    selected as (
        select i.order_id, i.order_date, i.category_name, i.quantity, i.quantity_from_stock,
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

SUMMARY = SCOPE + """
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
                     / nullif(count(*), 0), 2) as on_time_pct
        from dbt_dev_marts.rpt_shipments s
        where s.shipped_date between :start_day and :end_day
          and exists (select 1 from selected i where i.order_id = s.order_id)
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


@st.cache_data(ttl=300, max_entries=1, show_spinner=False)
def load_catalog():
    with connection() as conn:
        check_access(conn)
        bounds = conn.execute(text(BOUNDS)).mappings().one()
        products = [dict(row) for row in conn.execute(text(CATALOG)).mappings()]
    return bounds["first_day"], bounds["last_day"], products


@st.cache_data(ttl=300, max_entries=64, show_spinner=False)
def load_dashboard(start_day, end_day, category, product):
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
        categories = [dict(row) for row in conn.execute(text(CATEGORIES), params).mappings()]
    return summary, categories, datetime.now(timezone.utc)


def refresh():
    load_catalog.clear()
    load_dashboard.clear()
