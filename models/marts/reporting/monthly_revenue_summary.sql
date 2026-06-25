-- =====================================================================
-- monthly_revenue_summary.sql
-- KPI 3: Grain = one row per year-month
-- Location: models/marts/reporting/
-- Materialization: TABLE
-- =====================================================================

with

fct as (

    select *
    from {{ ref('fct_orders') }}
    where payment_status = 'success'

),

-- ---------------------------------------------------------------------
-- Base monthly aggregates: order counts, revenue, discount.
-- ---------------------------------------------------------------------
monthly_base as (

    select
        year(order_date) as order_year,
        month(order_date) as order_month,

        count(distinct order_id) as total_orders,
        sum(gross_amount) as total_gross_revenue,
        sum(net_amount) as total_net_revenue,
        sum(gross_amount - net_amount) as total_discount_given,
        avg(discount_pct) as avg_discount_pct

    from fct
    group by 1, 2

),

-- ---------------------------------------------------------------------
-- top_category: FIRST_VALUE(category) OVER (PARTITION BY year,month
-- ORDER BY SUM(net_amount) DESC). FIRST_VALUE is a window function, so
-- it needs to operate on rows already aggregated to (year, month,
-- category) grain -- we build that grain here first, then the window
-- function picks the category with the highest revenue per month by
-- ranking all categories within each month and taking the first row.
-- ---------------------------------------------------------------------
category_revenue_by_month as (

    select
        year(order_date) as order_year,
        month(order_date) as order_month,
        category,
        sum(net_amount) as category_net_revenue
    from fct
    group by 1, 2, 3

),

category_ranked as (

    select
        order_year,
        order_month,
        first_value(category) over (
            partition by order_year, order_month
            order by category_net_revenue desc
        ) as top_category
    from category_revenue_by_month
    -- DISTINCT collapses back down to one row per (year, month), since
    -- FIRST_VALUE repeats the same winning category on every row within
    -- a partition.
    qualify row_number() over (partition by order_year, order_month order by category_net_revenue desc) = 1

),

-- ---------------------------------------------------------------------
-- top_channel: same window-function pattern as top_category, but
-- ranking by order COUNT per channel instead of revenue.
-- ---------------------------------------------------------------------
channel_orders_by_month as (

    select
        year(order_date) as order_year,
        month(order_date) as order_month,
        channel,
        count(distinct order_id) as channel_order_count
    from fct
    group by 1, 2, 3

),

channel_ranked as (

    select
        order_year,
        order_month,
        first_value(channel) over (
            partition by order_year, order_month
            order by channel_order_count desc
        ) as top_channel
    from channel_orders_by_month
    qualify row_number() over (partition by order_year, order_month order by channel_order_count desc) = 1

)

select
    mb.order_year,
    mb.order_month,
    mb.total_orders,
    mb.total_gross_revenue,
    mb.total_net_revenue,
    mb.total_discount_given,
    round(mb.avg_discount_pct, 2) as avg_discount_pct,
    cr.top_category,
    chr.top_channel

from monthly_base as mb
left join category_ranked as cr
    on mb.order_year = cr.order_year
    and mb.order_month = cr.order_month
left join channel_ranked as chr
    on mb.order_year = chr.order_year
    and mb.order_month = chr.order_month