-- =====================================================================
-- product_performance.sql
-- KPI 4: Grain = one row per product
-- Location: models/marts/reporting/
-- Materialization: TABLE
-- =====================================================================

with

fct as (

    select *
    from {{ ref('fct_orders') }}

),

products as (

    select *
    from {{ ref('stg_products') }}

),

-- ---------------------------------------------------------------------
-- Aggregate sales facts per product. total_units_sold and
-- total_net_revenue are restricted to successful payments only, per
-- spec; avg_discount_pct is computed across all line items for that
-- product regardless of payment outcome (the spec doesn't restrict it
-- to success-only, unlike the revenue/units figures).
-- ---------------------------------------------------------------------
product_sales as (

    select
        product_id,
        product_name,
        category,
        sub_category,
        brand,
        margin_pct,
        is_low_stock,

        sum(case when payment_status = 'success' then quantity else 0 end)
            as total_units_sold,

        sum(case when payment_status = 'success' then net_amount else 0 end)
            as total_net_revenue,

        avg(discount_pct) as avg_discount_pct

    from fct
    group by 1, 2, 3, 4, 5, 6, 7

),

-- ---------------------------------------------------------------------
-- revenue_rank: RANK() OVER (PARTITION BY category ORDER BY
-- total_net_revenue DESC). Applied as its own step since it needs the
-- already-aggregated total_net_revenue from product_sales above.
-- ---------------------------------------------------------------------
ranked as (

    select
        *,
        rank() over (
            partition by category
            order by total_net_revenue desc
        ) as revenue_rank
    from product_sales

)

select
    ranked.product_id,
    ranked.product_name,
    ranked.category,
    ranked.sub_category,
    ranked.brand,
    ranked.margin_pct,
    ranked.is_low_stock,
    ranked.total_units_sold,
    ranked.total_net_revenue,
    round(ranked.avg_discount_pct, 2) as avg_discount_pct,
    ranked.revenue_rank,

    -- qty_on_hand, reorder_level, warehouse_code joined from stg_products
    products.qty_on_hand,
    products.reorder_level,
    products.warehouse_code

from ranked
left join products
    on ranked.product_id = products.product_id