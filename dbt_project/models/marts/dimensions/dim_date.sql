
with source_bounds as (
    select min(registration_date) as first_day, max(registration_date) as last_day
    from {{ ref('stg_customers') }}

    union all
    select
        min(least(ordered_at::date, required_date, planned_date, shipped_date)),
        max(greatest(ordered_at::date, required_date, planned_date, shipped_date))
    from {{ ref('stg_orders') }}

    union all
    select
        min(least(created_at::date, posted_at::date)),
        max(greatest(created_at::date, posted_at::date))
    from {{ ref('stg_payments') }}

    union all
    select
        min(least(created_at::date, planned_start_date, planned_end_date, completion_date)),
        max(greatest(created_at::date, planned_start_date, planned_end_date, completion_date))
    from {{ ref('stg_production_orders') }}

    union all
    select min(production_date), max(production_date)
    from {{ ref('stg_production_calendar') }}

    union all
    select min(production_date), max(production_date)
    from {{ ref('stg_production_plan') }}
),

bounds as (
    select
        date_trunc('year', coalesce(min(first_day), current_date)::timestamp)::date as first_date,
        (date_trunc('year', coalesce(max(last_day), current_date)::timestamp)
            + interval '1 year')::date - 1 as last_date
    from source_bounds
),

days as (
    select b.first_date + g.day_offset as calendar_date
    from bounds b
    cross join lateral generate_series(0, b.last_date - b.first_date) as g(day_offset)
)

select
    to_char(calendar_date::timestamp, 'YYYYMMDD')::integer as date_key,
    calendar_date,
    extract(year from calendar_date)::integer as calendar_year,
    extract(quarter from calendar_date)::integer as quarter_number,
    extract(month from calendar_date)::integer as month_number,
    extract(day from calendar_date)::integer as day_of_month,
    extract(isoyear from calendar_date)::integer as iso_week_year,
    extract(week from calendar_date)::integer as iso_week,
    extract(isodow from calendar_date)::integer as iso_weekday,
    extract(isodow from calendar_date) in (6, 7) as is_weekend,
    date_trunc('week', calendar_date::timestamp)::date as week_start_date,
    date_trunc('month', calendar_date::timestamp)::date as month_start_date,
    date_trunc('quarter', calendar_date::timestamp)::date as quarter_start_date,
    date_trunc('year', calendar_date::timestamp)::date as year_start_date
from days
