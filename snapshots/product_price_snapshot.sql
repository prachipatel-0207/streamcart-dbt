{% snapshot product_price_snapshot %}

{{
    config(
        target_schema='snapshots',
        unique_key='product_id',
        strategy='check',
        check_cols=['list_price', 'is_available']
    )
}}

with cleaned_text as (
    select
        regexp_replace(
            data,
            '"product_id":"[^"]*_STALE",',
            ''
        ) as cleaned_data,
        _loaded_at
    from {{ source('raw_streamcart', 'raw_products') }}

),

parsed as (
    select
        trim(parse_json(cleaned_data):product_id::string) as product_id,
        parse_json(cleaned_data):pricing:list_price::float as list_price,
        case
            when lower(parse_json(cleaned_data):is_available::string) in ('1', 'yes', 'true') then true
            else false
        end as is_available,
        _loaded_at
    from cleaned_text

),

latest_per_product as (

    select
        product_id,
        list_price,
        is_available,
        _loaded_at,
        row_number() over (
            partition by product_id
            order by _loaded_at desc
        ) as rn
    from parsed

)

select
    product_id,
    list_price,
    is_available,
    _loaded_at
from latest_per_product
where rn = 1

{% endsnapshot %}