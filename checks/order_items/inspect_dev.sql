
with source_keys as (
    select order_id, product_id from dbt_dev_staging.stg_order_items
),
fact_keys as (
    select order_id, product_id, order_item_key from dbt_dev_marts.fct_order_items
),
missing as (
    select order_id, product_id from source_keys
    except
    select order_id, product_id from fact_keys
),
extra as (
    select order_id, product_id from fact_keys
    except
    select order_id, product_id from source_keys
)
select (select count(*) from source_keys) as source_rows,
       count(*) as fact_rows,
       count(distinct order_item_key) as unique_keys,
       (select count(*) from missing) as missing_items,
       (select count(*) from extra) as extra_items
from fact_keys;

with expected as (
    select i.zamowienie_id as order_id, i.produkt_id as product_id,
           i.ilosc as quantity, i.cena_jednostkowa as unit_price,
           i.ilosc_z_magazynu as from_stock, i.ilosc_do_produkcji as to_produce,
           o.klient_id as customer_id, o.adres_dostawy_id as shipping_address_id,
           upper(trim(o.status)) as order_status, o.rabat as discount_rate,
           o.data_zlozenia as ordered_at, o.data_wysylki as shipped_date,
           o.wymagany_termin as required_date, o.planowany_termin as planned_date
    from raw.pozycje_zamowienia i
    left join raw.zamowienia o on o.zamowienie_id = i.zamowienie_id
)
select f.order_id, f.product_id, f.customer_id, f.order_status,
       f.quantity, f.quantity_from_stock, f.quantity_to_produce,
       f.unit_price, f.amount_after_discount, f.revenue_after_discount,
       f.shipped_date, f.required_date, f.is_shipped_before_required_date, f.is_shipped_on_time
from dbt_dev_marts.fct_order_items f
join expected e on e.order_id = f.order_id and e.product_id = f.product_id
left join dbt_dev_marts.dim_customers c on c.customer_id = e.customer_id
where e.ordered_at is null or e.order_status is null or c.customer_id is null or f.is_customer_missing
   or f.customer_id is distinct from e.customer_id
   or f.shipping_address_id is distinct from e.shipping_address_id
   or f.order_status is distinct from e.order_status
   or f.is_cancelled is distinct from (e.order_status = 'ANULOWANE')
   or f.quantity is distinct from e.quantity
   or f.quantity_from_stock is distinct from e.from_stock
   or f.quantity_to_produce is distinct from e.to_produce
   or f.quantity_from_stock + f.quantity_to_produce is distinct from f.quantity
   or f.requires_production is distinct from (e.to_produce > 0)
   or f.unit_price is distinct from e.unit_price
   or f.discount_rate is distinct from e.discount_rate
   or f.gross_amount is distinct from (e.quantity * e.unit_price)
   or f.amount_after_discount is null
   or abs(f.amount_after_discount - e.quantity * e.unit_price * (1 - e.discount_rate)) > 0.01
   or f.discount_amount is distinct from (f.gross_amount - f.amount_after_discount)
   or f.gross_revenue is distinct from
      (case when e.order_status = 'ANULOWANE' then 0 else f.gross_amount end)
   or f.revenue_after_discount is distinct from
      (case when e.order_status = 'ANULOWANE' then 0 else f.amount_after_discount end)
   or f.ordered_at is distinct from e.ordered_at
   or f.shipped_date is distinct from e.shipped_date
   or f.required_date is distinct from e.required_date
   or f.planned_date is distinct from e.planned_date
   or f.order_date_key is distinct from to_char(e.ordered_at, 'YYYYMMDD')::int
   or f.shipped_date_key is distinct from to_char(e.shipped_date, 'YYYYMMDD')::int
   or f.required_date_key is distinct from to_char(e.required_date, 'YYYYMMDD')::int
   or f.planned_date_key is distinct from to_char(e.planned_date, 'YYYYMMDD')::int
   or f.is_shipped_before_required_date is distinct from (e.shipped_date < e.required_date)
   or f.is_shipped_on_time is distinct from (e.shipped_date <= e.required_date)
order by 1, 2;

with totals as (
    select order_id, count(*) as n, sum(gross_amount) as gross,
           sum(discount_amount) as discount, sum(amount_after_discount) as after_discount
    from dbt_dev_marts.fct_order_items
    group by order_id
)
select coalesce(t.order_id, p.order_id) as order_id,
       t.n, p.item_line_count, t.gross, p.items_gross_amount,
       t.after_discount, p.items_after_discount,
       t.after_discount - p.items_after_discount as difference
from totals t
full outer join dbt_dev_intermediate.int_order_payments p on p.order_id = t.order_id
where t.order_id is null or p.order_id is null
   or t.n is distinct from p.item_line_count
   or t.gross is distinct from p.items_gross_amount
   or t.discount is distinct from p.discount_amount
   or t.after_discount is distinct from p.items_after_discount
   or t.after_discount + p.shipping_cost is distinct from p.order_total
order by 1;


with expected as (
    select i.order_id, i.product_id, count(s.dbt_scd_id) as matches,
           coalesce(min(s.dbt_scd_id::text), '__UNKNOWN__') as expected_key
    from dbt_dev_staging.stg_order_items i
    left join dbt_dev_staging.stg_orders o on o.order_id = i.order_id
    left join dbt_dev_snapshots.snp_products s
      on s.produkt_id = i.product_id
     and s.dbt_valid_from <= o.ordered_at
     and (o.ordered_at < s.dbt_valid_to or s.dbt_valid_to is null)
    group by i.order_id, i.product_id
)
select f.order_id, f.product_id, f.ordered_at, f.product_key,
       e.expected_key, e.matches, f.product_version_matches
from dbt_dev_marts.fct_order_items f
join expected e on e.order_id = f.order_id and e.product_id = f.product_id
left join dbt_dev_marts.dim_products d on d.product_key = f.product_key
where e.matches > 1 or f.product_version_matches is distinct from e.matches
   or d.product_key is null or f.product_key is distinct from e.expected_key
   or (e.matches = 1 and d.product_id is distinct from f.product_id)
   or d.is_unknown is distinct from (e.matches = 0)
order by 1, 2;


with first_seen as (
    select product_id, min(valid_from) as first_observation
    from dbt_dev_marts.dim_products
    where not is_unknown
    group by product_id
)
select count(*) as total_items,
       count(*) filter (where f.product_version_matches = 1) as matched_items,
       count(*) filter (where f.product_version_matches > 1) as ambiguous_items,
       count(*) filter (where f.ordered_at is null) as missing_order,
       count(*) filter (where f.ordered_at is not null and s.first_observation is null) as missing_product,
       count(*) filter (where f.product_version_matches = 0
                        and f.ordered_at < s.first_observation) as before_first_snapshot,
       count(*) filter (where f.product_version_matches = 0
                        and f.ordered_at >= s.first_observation) as history_gap
from dbt_dev_marts.fct_order_items f
left join first_seen s on s.product_id = f.product_id;
