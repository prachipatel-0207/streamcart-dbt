{% set categories = ['Electronics', 'Apparel', 'Home Goods'] %}

with orders_with_category as (
    select
        o.customer_id,
        o.net_amount,
        p.category
    from {{ ref('stg_orders') }} as o
    left join {{ ref('stg_products') }} as p
        on o.product_id = p.product_id
)

select
    customer_id,

    {% for cat in categories %}
    sum(
        case
            when category = '{{ cat }}'
            then net_amount
            else 0
        end
    ) as {{ cat | lower | replace(' ', '_') }}_revenue
    {%- if not loop.last %},{% endif %}
    {% endfor %}

from orders_with_category
group by customer_id