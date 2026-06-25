with orders as (
    select *
    from {{ ref('stg_orders') }}
    where event_type = 'order_placed'

),

products as (
    select *
    from {{ ref('stg_products') }}

)
select
    orders.event_id,orders.event_type,orders.occurred_at,
    orders.customer_id,orders.customer_name,orders.email,
    orders.phone,orders.customer_tier,orders.city,
    orders.country_code,orders.order_id,orders.channel,
    orders.order_date,orders.currency_code,orders.order_total,
    orders.product_id,orders.quantity,orders.unit_price,
    orders.discount_pct,orders.payment_method,orders.payment_status,
    orders.gross_amount,orders.net_amount,products.product_name,
    products.category,products.sub_category,products.brand,
    products.margin_pct,products.is_low_stock,

    case
        when orders.discount_pct > 0 then true
        else false
    end as is_discounted

from orders
left join products
    on orders.product_id = products.product_id