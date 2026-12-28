
with names(model) as (
    values ('int_order_payments'), ('int_production_delays'), ('int_daily_capacity')
),
all_keys as (
    select 'int_order_payments' as model, cast(order_id as text) as key_value, 1 as src, 0 as dst
    from dbt_dev_staging.stg_orders
    union all
    select 'int_order_payments', cast(order_id as text), 0, 1
    from dbt_dev_intermediate.int_order_payments
    union all
    select 'int_production_delays', cast(production_order_id as text), 1, 0
    from dbt_dev_staging.stg_production_orders
    union all
    select 'int_production_delays', cast(production_order_id as text), 0, 1
    from dbt_dev_intermediate.int_production_delays
    union all
    select 'int_daily_capacity', cast(production_date as text), 1, 0
    from dbt_dev_staging.stg_production_calendar
    union all
    select 'int_daily_capacity', cast(production_date as text), 0, 1
    from dbt_dev_intermediate.int_daily_capacity
),
key_counts as (
    select model, key_value, sum(src) as source_count, sum(dst) as model_count
    from all_keys
    group by model, key_value
)
select n.model,
       coalesce(sum(k.source_count), 0) as source_rows,
       coalesce(sum(k.model_count), 0) as model_rows,
       count(*) filter (where k.model is not null and
           (k.key_value is null or k.source_count <> 1 or k.model_count <> 1)) as key_issues
from names n
left join key_counts k on k.model = n.model
group by n.model
order by n.model;
with items as (
    select zamowienie_id, sum(ilosc * cena_jednostkowa) as gross
    from raw.pozycje_zamowienia group by zamowienie_id
),
payments as (
    select zamowienie_id, count(*) as attempts,
           sum(case when status = 'ZAKSIEGOWANA' then kwota else 0 end) as paid
    from raw.platnosci group by zamowienie_id
),
expected as (
    select o.zamowienie_id as order_id,
           round(coalesce(i.gross, 0) * (1 - o.rabat), 2) + o.koszt_wysylki as total,
           coalesce(p.paid, 0) as paid, coalesce(p.attempts, 0) as attempts
    from raw.zamowienia o
    left join items i on i.zamowienie_id = o.zamowienie_id
    left join payments p on p.zamowienie_id = o.zamowienie_id
)
select m.order_id, m.order_status, m.item_line_count,
       e.total as expected_total, m.order_total,
       e.paid as expected_paid, m.posted_amount, m.remaining_amount, m.outstanding_amount
from expected e
join dbt_dev_intermediate.int_order_payments m on m.order_id = e.order_id
where m.order_total is distinct from e.total
   or m.posted_amount is distinct from e.paid
   or m.payment_attempt_count is distinct from e.attempts
   or m.remaining_amount is distinct from e.total - e.paid
   or m.item_line_count = 0
   or (m.order_status = 'OPLACONE' and e.paid < e.total)
   or (m.is_cancelled and m.outstanding_amount is distinct from 0)
order by m.order_id;

with measured as (
    select zlecenie_id, zamowienie_id, status,
           case when status = 'ZAKONCZONE' then data_zakonczenia - planowany_koniec end as delta
    from raw.zlecenia_produkcyjne
),
expected as (
    select zlecenie_id, zamowienie_id, status, delta,
           case when delta < 0 then 0 else delta end as late_days,
           case when zamowienie_id is not null then
               count(delta) over (partition by zamowienie_id) end as evaluated,
           case when zamowienie_id is not null then
               count(*) filter (where delta > 0) over (partition by zamowienie_id) end as delayed,
           case when zamowienie_id is not null then
               max(case when delta < 0 then 0 else delta end)
               over (partition by zamowienie_id) end as max_delay
    from measured
)
select d.production_order_id, d.order_id, d.production_status, d.planned_end_date,
       d.completion_date, e.delta as expected_variance, d.completion_variance_days,
       d.delay_days, d.is_delayed, d.order_max_delay_days
from expected e
join dbt_dev_intermediate.int_production_delays d on d.production_order_id = e.zlecenie_id
where d.completion_variance_days is distinct from e.delta
   or d.delay_days is distinct from e.late_days
   or d.is_delayed is distinct from (e.delta > 0)
   or d.order_evaluated_job_count is distinct from e.evaluated
   or d.order_delayed_job_count is distinct from e.delayed
   or d.order_max_delay_days is distinct from e.max_delay
   or (e.status = 'ZAKONCZONE' and e.delta is null)
order by d.production_order_id;

with plan as (
    select p.data as production_date,
           sum(p.przydzielone_rbh) as total_hours,
           sum(case when j.zamowienie_id is not null then p.przydzielone_rbh else 0 end) as orders,
           sum(case when j.zlecenie_id is not null and j.zamowienie_id is null
                    then p.przydzielone_rbh else 0 end) as stock
    from raw.plan_produkcji p
    left join raw.zlecenia_produkcyjne j on j.zlecenie_id = p.zlecenie_id
    group by p.data
),
expected as (
    select coalesce(c.data, p.production_date) as production_date,
           c.dostepne_rbh as available, coalesce(p.total_hours, 0) as allocated,
           coalesce(p.orders, 0) as orders, coalesce(p.stock, 0) as stock
    from raw.kalendarz_produkcji c
    full outer join plan p on p.production_date = c.data
)
select e.production_date, e.available, e.allocated, d.order_labor_hours,
       d.stock_labor_hours, d.unmatched_labor_hours, d.free_labor_hours,
       d.capacity_utilization_pct, d.is_over_capacity
from expected e
left join dbt_dev_intermediate.int_daily_capacity d on d.production_date = e.production_date
where e.available is null or d.production_date is null
   or d.available_labor_hours is distinct from e.available
   or d.allocated_labor_hours is distinct from e.allocated
   or d.order_labor_hours is distinct from e.orders
   or d.stock_labor_hours is distinct from e.stock
   or d.unmatched_labor_hours is distinct from 0
   or d.free_labor_hours is distinct from e.available - e.allocated
   or d.capacity_utilization_pct is distinct from round(100.0 * e.allocated / nullif(e.available, 0), 1)
   or d.is_over_capacity is distinct from (e.allocated > e.available)
   or e.allocated > e.available
order by e.production_date;
