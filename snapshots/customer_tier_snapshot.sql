{% snapshot customer_tier_snapshot %}
{{
    config(
        target_schema='snapshots',
        unique_key='customer_id',
        strategy='timestamp',
        updated_at='_loaded_at'
    )
}}

with parsed as (
    select
        trim(parse_json(data):customer:id::string) as customer_id,
        coalesce(
            initcap(lower(parse_json(data):customer:tier::string)),
            'Standard'
        ) as customer_tier,
        initcap(lower(parse_json(data):customer:address:city::string)) as city,
        _loaded_at
    from {{ source('raw_streamcart', 'raw_orders') }}

),

latest_per_customer as (

    select
        customer_id,
        customer_tier,
        city,
        _loaded_at,
        row_number() over (
            partition by customer_id
            order by _loaded_at desc
        ) as rn
    from parsed

)

select
    customer_id,
    customer_tier,
    city,
    _loaded_at
from latest_per_customer
where rn = 1

{% endsnapshot %}