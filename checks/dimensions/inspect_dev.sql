
select 'dim_date' as model_name,
       (max(calendar_date) - min(calendar_date) + 1)::bigint as expected_rows,
       count(*) as model_rows, count(distinct date_key) as unique_keys,
       count(*) filter (where date_key is null) as null_keys
from dbt_dev_marts.dim_date
union all
select 'dim_customers', (select count(*) from dbt_dev_staging.stg_customers),
       count(*), count(distinct customer_id), count(*) filter (where customer_id is null)
from dbt_dev_marts.dim_customers
union all
select 'dim_products', (select count(*) + 1 from dbt_dev_snapshots.snp_products),
       count(*), count(distinct product_key), count(*) filter (where product_key is null)
from dbt_dev_marts.dim_products
union all
select 'dim_payment_methods', (select count(*) from dbt_dev_staging.stg_payment_methods),
       count(*), count(distinct payment_method_id), count(*) filter (where payment_method_id is null)
from dbt_dev_marts.dim_payment_methods
order by 1;

with event_dates as (
    select registration_date as d from dbt_dev_staging.stg_customers
    union all
    select unnest(array[ordered_at::date, required_date, planned_date, shipped_date])
    from dbt_dev_staging.stg_orders
    union all
    select unnest(array[created_at::date, posted_at::date]) from dbt_dev_staging.stg_payments
    union all
    select unnest(array[created_at::date, planned_start_date, planned_end_date, completion_date])
    from dbt_dev_staging.stg_production_orders
    union all
    select production_date from dbt_dev_staging.stg_production_calendar
    union all
    select production_date from dbt_dev_staging.stg_production_plan
),
span as (
    select
        make_date(extract(year from coalesce(min(d), current_date))::int, 1, 1) as first_day,
        make_date(extract(year from coalesce(max(d), current_date))::int, 12, 31) as last_day
    from event_dates
),
expected as (
    select g.day_ts::date as d
    from span s
    cross join lateral generate_series(
        s.first_day::timestamp, s.last_day::timestamp, interval '1 day'
    ) as g(day_ts)
)
select e.d as expected_date, m.calendar_date, m.date_key, m.iso_week_year, m.iso_week
from expected e
full outer join dbt_dev_marts.dim_date m on m.calendar_date = e.d
where e.d is null or m.calendar_date is null
   or m.date_key is distinct from to_char(e.d, 'YYYYMMDD')::int
   or m.iso_week_year is distinct from to_char(e.d, 'IYYY')::int
   or m.iso_week is distinct from to_char(e.d, 'IW')::int
   or m.week_start_date is distinct from (e.d - (to_char(e.d, 'ID')::int - 1))
   or m.is_weekend is distinct from (to_char(e.d, 'ID')::int >= 6)
   or m.month_start_date is distinct from make_date(m.calendar_year, m.month_number, 1)
   or m.quarter_start_date is distinct from make_date(m.calendar_year, 3 * m.quarter_number - 2, 1)
   or m.year_start_date is distinct from make_date(m.calendar_year, 1, 1)
order by 1;

select 'customer' as entity, coalesce(s.customer_id, d.customer_id) as entity_id
from dbt_dev_staging.stg_customers s
full outer join dbt_dev_marts.dim_customers d on d.customer_id = s.customer_id
where s.customer_id is null or d.customer_id is null
   or d.primary_address_count > 1 or d.customer_name is null
   or d.is_b2b_customer is distinct from s.is_b2b_customer
   or (d.primary_address_count = 1 and d.primary_country_name is null)
union all
select 'payment_method', coalesce(s.payment_method_id, d.payment_method_id)
from dbt_dev_staging.stg_payment_methods s
full outer join dbt_dev_marts.dim_payment_methods d on d.payment_method_id = s.payment_method_id
where s.payment_method_id is null or d.payment_method_id is null
   or d.payment_method_name is null
   or d.payment_method_name is distinct from s.payment_method_name
   or d.is_deferred_payment is distinct from s.is_deferred_payment
order by 1, 2;

with timeline as (
    select *,
           lead(valid_from) over (partition by product_id order by valid_from, product_key) as next_start
    from dbt_dev_marts.dim_products
    where not is_unknown
),
current_versions as (
    select * from timeline where is_current
)
select 'invalid_period' as issue, product_id, product_key
from timeline
where product_id is null or valid_from is null or valid_to <= valid_from
   or is_current is distinct from (valid_to is null)
   or (next_start is not null and (valid_to is null or valid_to > next_start))
union all
select 'current_mismatch', coalesce(s.product_id, d.product_id), d.product_key
from dbt_dev_staging.stg_products s
full outer join current_versions d on d.product_id = s.product_id
where s.product_id is null or d.product_id is null
   or d.catalog_price is distinct from s.catalog_price
   or d.assembly_hours is distinct from s.assembly_hours
   or d.is_active is distinct from s.is_active
union all
select 'snapshot_mismatch', coalesce(s.produkt_id, d.product_id), coalesce(s.dbt_scd_id::text, d.product_key)
from dbt_dev_snapshots.snp_products s
full outer join timeline d on d.product_key = s.dbt_scd_id::text
where d.product_key is null or s.dbt_scd_id is null
   or d.product_id is distinct from s.produkt_id
   or d.valid_from is distinct from s.dbt_valid_from or d.valid_to is distinct from s.dbt_valid_to
   or d.catalog_price is distinct from s.cena_katalogowa
   or d.assembly_hours is distinct from s.czas_montazu_rbh
   or d.is_active is distinct from s.aktywny
union all
select 'invalid_unknown', null, '__UNKNOWN__'
where (select count(*) from dbt_dev_marts.dim_products where is_unknown) <> 1
   or not exists (
       select 1 from dbt_dev_marts.dim_products
       where is_unknown and product_key = '__UNKNOWN__' and not is_current
         and product_id is null and valid_from is null and valid_to is null
         and is_active is null and catalog_price is null and assembly_hours is null
   )
order by 1, 2;

with first_seen as (
    select product_id, min(valid_from) as first_observation
    from dbt_dev_marts.dim_products
    where not is_unknown
    group by product_id
),
matches as (
    select i.order_id, i.product_id, o.ordered_at, f.first_observation,
           count(d.product_key) as n
    from dbt_dev_staging.stg_order_items i
    left join dbt_dev_staging.stg_orders o on o.order_id = i.order_id
    left join first_seen f on f.product_id = i.product_id
    left join dbt_dev_marts.dim_products d
      on d.product_id = i.product_id
     and not d.is_unknown
     and d.valid_from <= o.ordered_at
     and (o.ordered_at < d.valid_to or d.valid_to is null)
    group by i.order_id, i.product_id, o.ordered_at, f.first_observation
)
select count(*) as total_items,
       count(*) filter (where n = 1) as matched_items,
       count(*) filter (where n > 1) as ambiguous_items,
       count(*) filter (where ordered_at is null) as missing_order,
       count(*) filter (where ordered_at is not null and first_observation is null) as missing_product,
       count(*) filter (where n = 0 and ordered_at < first_observation) as before_first_snapshot,
       count(*) filter (where n = 0 and ordered_at >= first_observation) as history_gap
from matches;
