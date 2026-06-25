-- =====================================================================
-- channel_performance_summary.sql
-- KPI 5: Grain = one row per channel per order_date
-- Location: models/marts/reporting/
-- Materialization: TABLE
-- =====================================================================

with

fct as (

    select *
    from {{ ref('fct_orders') }}

),

-- ---------------------------------------------------------------------
-- Base daily-channel aggregates.
-- ---------------------------------------------------------------------
daily_channel_base as (

    select
        order_date,
        channel,

        count(distinct order_id) as total_orders,

        count(distinct case when payment_status = 'success' then order_id end)
            as successful_orders,

        -- cancelled_orders: stg_orders.payment_status only ever takes
        -- the values 'success' / 'failed' / 'pending' -- there is no
        -- literal 'cancelled' payment status. True order-cancellation
        -- events exist as a separate event_type ('order_cancelled') in
        -- the raw data, but those rows are filtered out upstream in
        -- int_orders_enriched (which keeps only event_type =
        -- 'order_placed'), so they never reach fct_orders at all.
        -- 'failed' is used here as the closest available proxy for an
        -- order that did not successfully complete.
        count(distinct case when payment_status = 'failed' then order_id end)
            as cancelled_orders,

        sum(case when payment_status = 'success' then gross_amount else 0 end)
            as total_gross_revenue,

        sum(case when payment_status = 'success' then net_amount else 0 end)
            as total_net_revenue

    from fct
    group by 1, 2

),

-- ---------------------------------------------------------------------
-- most_used_payment_method: rank payment methods by order count within
-- each (order_date, channel) group, then keep only the top-ranked one.
-- This is the "RANK-based subquery" approach the spec explicitly
-- allows as an alternative to a MODE() aggregate.
-- ---------------------------------------------------------------------
payment_method_counts as (

    select
        order_date,
        channel,
        payment_method,
        count(distinct order_id) as method_order_count
    from fct
    group by 1, 2, 3

),

payment_method_ranked as (

    select
        order_date,
        channel,
        payment_method as most_used_payment_method
    from payment_method_counts
    qualify row_number() over (
        partition by order_date, channel
        order by method_order_count desc
    ) = 1

)

select
    base.order_date,
    base.channel,
    base.total_orders,
    base.successful_orders,
    base.cancelled_orders,

    -- success_rate_pct: successful_orders / NULLIF(total_orders,0) * 100
    round(
        {{ dbt_utils.safe_divide('base.successful_orders', 'base.total_orders') }} * 100,
        2
    ) as success_rate_pct,

    base.total_gross_revenue,
    base.total_net_revenue,

    pmr.most_used_payment_method

from daily_channel_base as base
left join payment_method_ranked as pmr
    on base.order_date = pmr.order_date
    and base.channel = pmr.channel