
select d.month_start_date, f.is_make_to_stock,
       count(*) as completed_jobs,
       sum(f.completed_quantity) as units_produced,
       sum(f.completed_production_cost) as completed_cost,
       sum(f.required_labor_hours) as required_hours,
       count(f.is_delayed) as evaluated_jobs,
       count(*) filter (where f.is_delayed) as delayed_jobs,
       round(100.0 * count(*) filter (where f.is_delayed)
             / nullif(count(f.is_delayed), 0), 2) as delayed_pct,
       round(avg(f.delay_days) filter (where f.is_delayed), 2) as avg_days_if_late
from dbt_dev_marts.fct_production_orders f
join dbt_dev_marts.dim_date d on d.date_key = f.completion_date_key
where f.is_completed
group by d.month_start_date, f.is_make_to_stock
order by 1, 2;

select d.month_start_date,
       sum(f.available_labor_hours) as available_hours,
       sum(f.order_labor_hours) as hours_for_orders,
       sum(f.stock_labor_hours) as hours_for_stock,
       sum(f.free_labor_hours) as free_hours,
       round(100.0 * sum(f.allocated_labor_hours)
             / nullif(sum(f.available_labor_hours), 0), 1) as planned_utilization_pct,
       count(*) filter (where f.is_over_capacity) as overloaded_days
from dbt_dev_marts.fct_daily_capacity f
join dbt_dev_marts.dim_date d on d.date_key = f.production_date_key
group by d.month_start_date
order by 1;

select m.payment_method_name, f.is_deferred_payment,
       count(*) as attempts,
       count(*) filter (where f.is_pending) as pending,
       count(*) filter (where f.is_rejected) as rejected,
       count(*) filter (where f.is_rejected and f.order_status = 'ANULOWANE')
           as rejected_on_cancelled_orders,
       round(100.0 * count(*) filter (where f.is_rejected)
             / nullif(count(*) filter (where f.is_posted or f.is_rejected or f.is_refunded), 0), 2)
           as rejected_pct_resolved,
       sum(f.posted_amount) as posted_amount,
       sum(f.refunded_amount) as refunded_amount,
       round(avg(f.posting_seconds) filter (where f.is_posted) / 60.0, 2)
           as avg_minutes_currently_posted
from dbt_dev_marts.fct_payments f
left join dbt_dev_marts.dim_payment_methods m on m.payment_method_id = f.payment_method_id
group by m.payment_method_id, m.payment_method_name, f.is_deferred_payment
order by attempts desc, m.payment_method_name;

select product_version_matches, count(*) as jobs,
       sum(completed_quantity) as units_produced,
       sum(completed_production_cost) as completed_cost
from dbt_dev_marts.fct_production_orders
group by product_version_matches
order by product_version_matches;
