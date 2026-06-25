with customers as (
    select *
    from {{ ref('int_customer_summary') }}

)
-- ,

-- country_lookup as (
--     select *
--     from {{ ref('country_config') }}
-- )

select
    customers.customer_id,
    customers.customer_name,
    customers.email,
    customers.phone,
    customers.customer_tier,
    customers.city,
    customers.country_code,
    customers.total_orders,
    customers.total_gross_revenue,
    customers.total_net_revenue,
    customers.avg_order_value,
    customers.customer_segment,
    customers.days_since_last_order,

    -- country_name, region, currency_default: joined in from the
    -- country_config seed
    country_lookup.country_name,
    country_lookup.region,
    country_lookup.currency_default

from customers
left join {{ ref('country_config') }} country_lookup
    on customers.country_code = country_lookup.country_code