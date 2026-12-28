
with names(model) as (
    values ('fct_production_orders'), ('fct_daily_capacity'), ('fct_payments')
),
keys_by_side as (
    select 'fct_production_orders' as model, cast(zlecenie_id as text) as entity_key,
           1 as src, 0 as dst from raw.zlecenia_produkcyjne
    union all
    select 'fct_production_orders', cast(production_order_id as text), 0, 1
    from dbt_dev_marts.fct_production_orders
    union all
    select 'fct_daily_capacity', cast(data as text), 1, 0 from raw.kalendarz_produkcji
    union all
    select 'fct_daily_capacity', cast(production_date as text), 0, 1
    from dbt_dev_marts.fct_daily_capacity
    union all
    select 'fct_payments', cast(platnosc_id as text), 1, 0 from raw.platnosci
    union all
    select 'fct_payments', cast(payment_id as text), 0, 1 from dbt_dev_marts.fct_payments
),
counts as (
    select model, entity_key, sum(src) as source_rows, sum(dst) as fact_rows
    from keys_by_side group by model, entity_key
)
select n.model, coalesce(sum(c.source_rows), 0) as source_rows,
       coalesce(sum(c.fact_rows), 0) as fact_rows,
       count(*) filter (where c.model is not null and
           (c.entity_key is null or c.source_rows <> 1 or c.fact_rows <> 1)) as key_issues
from names n left join counts c on c.model = n.model
group by n.model order by n.model;

with expected as (
    select z.*, upper(trim(z.status)) as job_status,
           case when upper(trim(z.status)) = 'ZAKONCZONE'
                then z.data_zakonczenia - z.planowany_koniec end as delta
    from raw.zlecenia_produkcyjne z
)
select f.production_order_id, f.production_status, f.unit_cost, f.quantity,
       f.production_order_cost, f.completed_production_cost, f.required_labor_hours,
       e.delta as expected_variance, f.completion_variance_days, f.delay_days
from dbt_dev_marts.fct_production_orders f
join expected e on e.zlecenie_id = f.production_order_id
left join raw.zamowienia o on o.zamowienie_id = e.zamowienie_id
left join dbt_dev_marts.dim_customers c on c.customer_id = f.customer_id
where f.production_status is distinct from e.job_status
   or f.product_id is distinct from e.produkt_id
   or f.order_id is distinct from e.zamowienie_id
   or f.customer_id is distinct from o.klient_id
   or (e.zamowienie_id is not null and c.customer_id is null)
   or f.is_make_to_stock is distinct from (e.zamowienie_id is null)
   or f.is_completed is distinct from (e.job_status = 'ZAKONCZONE')
   or f.quantity is distinct from e.ilosc
   or f.unit_cost is distinct from e.koszt_jednostkowy
   or f.labor_hours_per_unit is distinct from e.rbh_na_sztuke
   or f.required_labor_hours is distinct from e.wymagane_rbh
   or f.required_labor_hours is distinct from (e.ilosc * e.rbh_na_sztuke)
   or f.production_order_cost is distinct from (e.ilosc * e.koszt_jednostkowy)
   or f.completed_quantity is distinct from
        (case when e.job_status = 'ZAKONCZONE' then e.ilosc else 0 end)
   or f.completed_production_cost is distinct from
        (case when e.job_status = 'ZAKONCZONE' then e.ilosc * e.koszt_jednostkowy else 0 end)
   or f.created_at is distinct from e.data_utworzenia
   or f.planned_start_date is distinct from e.planowany_start
   or f.planned_end_date is distinct from e.planowany_koniec
   or f.completion_date is distinct from e.data_zakonczenia
   or f.created_date_key is distinct from to_char(e.data_utworzenia, 'YYYYMMDD')::int
   or f.planned_start_date_key is distinct from to_char(e.planowany_start, 'YYYYMMDD')::int
   or f.planned_end_date_key is distinct from to_char(e.planowany_koniec, 'YYYYMMDD')::int
   or f.completion_date_key is distinct from to_char(e.data_zakonczenia, 'YYYYMMDD')::int
   or f.completion_variance_days is distinct from e.delta
   or f.delay_days is distinct from (case when e.delta < 0 then 0 else e.delta end)
   or f.is_delayed is distinct from (e.delta > 0)
   or (e.job_status = 'ZAKONCZONE' and e.delta is null)
order by 1;

with expected as (
    select j.zlecenie_id, j.data_utworzenia, min(s.dbt_valid_from) as first_seen,
           count(s.dbt_scd_id) filter (
               where s.dbt_valid_from <= j.data_utworzenia
                 and (j.data_utworzenia < s.dbt_valid_to or s.dbt_valid_to is null)
           ) as n,
           min(s.dbt_scd_id::text) filter (
               where s.dbt_valid_from <= j.data_utworzenia
                 and (j.data_utworzenia < s.dbt_valid_to or s.dbt_valid_to is null)
           ) as version_key
    from raw.zlecenia_produkcyjne j
    left join dbt_dev_snapshots.snp_products s on s.produkt_id = j.produkt_id
    group by j.zlecenie_id, j.data_utworzenia
)
select f.production_order_id, f.product_id, f.created_at, f.product_key,
       e.n as expected_matches, f.product_version_matches, e.first_seen
from dbt_dev_marts.fct_production_orders f
join expected e on e.zlecenie_id = f.production_order_id
left join dbt_dev_marts.dim_products d on d.product_key = f.product_key
where e.n > 1 or e.first_seen is null
   or (e.n = 0 and e.data_utworzenia >= e.first_seen)
   or f.product_version_matches is distinct from e.n
   or f.product_key is distinct from coalesce(e.version_key, '__UNKNOWN__')
   or d.product_key is null or d.is_unknown is distinct from (e.n = 0)
   or (e.n = 1 and d.product_id is distinct from f.product_id)
order by 1;

with plan as (
    select p.data as work_date,
           sum(p.przydzielone_rbh) as allocated,
           sum(case when j.zamowienie_id is not null then p.przydzielone_rbh else 0 end) as for_orders,
           sum(case when j.zlecenie_id is not null and j.zamowienie_id is null
                    then p.przydzielone_rbh else 0 end) as for_stock
    from raw.plan_produkcji p
    left join raw.zlecenia_produkcyjne j on j.zlecenie_id = p.zlecenie_id
    group by p.data
),
expected as (
    select coalesce(c.data, p.work_date) as work_date, c.dostepne_rbh as available,
           coalesce(p.allocated, 0) as allocated, coalesce(p.for_orders, 0) as for_orders,
           coalesce(p.for_stock, 0) as for_stock
    from raw.kalendarz_produkcji c
    full outer join plan p on p.work_date = c.data
)
select e.work_date, e.available, e.allocated, f.order_labor_hours, f.stock_labor_hours,
       f.unmatched_labor_hours, f.free_labor_hours, f.capacity_utilization_pct, f.is_over_capacity
from expected e
left join dbt_dev_marts.fct_daily_capacity f on f.production_date = e.work_date
where e.available is null or f.production_date is null
   or f.production_date_key is distinct from to_char(e.work_date, 'YYYYMMDD')::int
   or f.available_labor_hours is distinct from e.available
   or f.has_capacity is distinct from (e.available > 0)
   or f.allocated_labor_hours is distinct from e.allocated
   or f.order_labor_hours is distinct from e.for_orders
   or f.stock_labor_hours is distinct from e.for_stock
   or f.unmatched_labor_hours is distinct from 0
   or f.free_labor_hours is distinct from (e.available - e.allocated)
   or f.capacity_utilization_pct is distinct from round(100.0 * e.allocated / nullif(e.available, 0), 1)
   or f.is_over_capacity is distinct from (e.allocated > e.available)
   or e.allocated > e.available
order by 1;

with expected as (
    select p.*, upper(trim(p.status)) as payment_status
    from raw.platnosci p
)
select f.payment_id, f.order_id, f.payment_status, f.created_at, f.posted_at,
       f.posting_seconds, f.has_posting_time_issue, f.amount, f.posted_amount, f.refunded_amount
from dbt_dev_marts.fct_payments f
join expected e on e.platnosc_id = f.payment_id
left join raw.zamowienia o on o.zamowienie_id = e.zamowienie_id
left join dbt_dev_marts.dim_customers c on c.customer_id = f.customer_id
left join dbt_dev_marts.dim_payment_methods m on m.payment_method_id = f.payment_method_id
where c.customer_id is null or m.payment_method_id is null
   or f.order_id is distinct from e.zamowienie_id
   or f.customer_id is distinct from o.klient_id
   or f.order_status is distinct from upper(trim(o.status))
   or f.payment_method_id is distinct from e.metoda_id
   or f.is_deferred_payment is distinct from m.is_deferred_payment
   or f.transaction_id is distinct from e.id_transakcji
   or f.payment_status is distinct from e.payment_status
   or f.is_posted is distinct from (e.payment_status = 'ZAKSIEGOWANA')
   or f.is_rejected is distinct from (e.payment_status = 'ODRZUCONA')
   or f.is_pending is distinct from (e.payment_status = 'OCZEKUJACA')
   or f.is_refunded is distinct from (e.payment_status = 'ZWROCONA')
   or f.amount is distinct from e.kwota
   or f.posted_amount is distinct from (case when e.payment_status = 'ZAKSIEGOWANA' then e.kwota else 0 end)
   or f.refunded_amount is distinct from (case when e.payment_status = 'ZWROCONA' then e.kwota else 0 end)
   or f.created_at is distinct from e.data_utworzenia
   or f.posted_at is distinct from e.data_zaksiegowania
   or f.created_date_key is distinct from to_char(e.data_utworzenia, 'YYYYMMDD')::int
   or f.posted_date_key is distinct from to_char(e.data_zaksiegowania, 'YYYYMMDD')::int
   or f.has_posting_time_issue is distinct from false
   or (e.payment_status in ('ZAKSIEGOWANA','ZWROCONA')) <> (e.data_zaksiegowania is not null)
   or e.data_zaksiegowania < e.data_utworzenia
   or f.posting_seconds is distinct from
      (extract(epoch from e.data_zaksiegowania) - extract(epoch from e.data_utworzenia))
order by 1;

with amounts as (
    select order_id, count(*) as attempts, count(*) filter (where is_rejected) as rejected,
           count(*) filter (where is_posted) as posted, sum(posted_amount) as paid,
           sum(refunded_amount) as refunded
    from dbt_dev_marts.fct_payments
    group by order_id
)
select coalesce(a.order_id, i.order_id) as order_id,
       a.attempts, i.payment_attempt_count, a.paid, i.posted_amount, a.refunded, i.refunded_amount
from amounts a
full outer join dbt_dev_intermediate.int_order_payments i on i.order_id = a.order_id
where i.order_id is null
   or coalesce(a.attempts, 0) is distinct from i.payment_attempt_count
   or coalesce(a.rejected, 0) is distinct from i.rejected_payment_count
   or coalesce(a.posted, 0) is distinct from i.posted_payment_count
   or coalesce(a.paid, 0) is distinct from i.posted_amount
   or coalesce(a.refunded, 0) is distinct from i.refunded_amount
order by 1;
