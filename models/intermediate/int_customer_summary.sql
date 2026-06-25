with orders_enriched as (

    select *
    from {{ ref('int_orders_enriched') }}

),

customer_orders as (

    select
        customer_id,

        count(distinct case when payment_status = 'success' then order_id end)
            as total_orders,

        sum(case when payment_status = 'success' then gross_amount else 0 end)
            as total_gross_revenue,

        sum(case when payment_status = 'success' then net_amount else 0 end)
            as total_net_revenue,

        max(order_date) as last_order_date

    from orders_enriched
    group by customer_id

),
customer_attributes as (

    select
        customer_id,
        customer_name,
        email,
        phone,
        customer_tier,
        city,
        country_code,
        row_number() over (partition by customer_id order by order_date desc) as rn
    from orders_enriched

)

select
    attrs.customer_id,
    attrs.customer_name,
    attrs.email,
    attrs.phone,
    attrs.customer_tier,
    attrs.city,
    attrs.country_code,

    co.total_orders,
    co.total_gross_revenue,
    co.total_net_revenue,

    round(
        {{ dbt_utils.safe_divide('co.total_net_revenue', 'co.total_orders') }},
        2
    ) as avg_order_value,

    case
        when co.total_orders >= 10 then 'Platinum'
        when co.total_orders >= 5 then 'Gold'
        when co.total_orders >= 2 then 'Silver'
        else 'Bronze'
    end as customer_segment,

    datediff('day', co.last_order_date, current_date()) as days_since_last_order

from customer_attributes as attrs
inner join customer_orders as co
    on attrs.customer_id = co.customer_id
where attrs.rn = 1