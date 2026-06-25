{{ config(materialized='view') }}

with

cleaned_text as (

    select
        regexp_replace(
            data,
            '"product_id":"[^"]*_STALE",',
            ''
        ) as cleaned_data,
        _loaded_at
    from {{ source('raw_streamcart', 'raw_products') }}

),

source as (

    select
        parse_json(cleaned_data) as parsed,
        _loaded_at
    from cleaned_text

),


deduped_products as (

    select
        parsed,
        _loaded_at,
        row_number() over (
            partition by parsed:product_id::string
            order by _loaded_at desc
        ) as rn
    from source

),

filtered as (

    select
        parsed,
        _loaded_at
    from deduped_products
    where rn = 1

),


extracted as (

    select
        -- product_id: TRIM(). Already deduplicated in Step 3.
        trim(parsed:product_id::string) as product_id,

        -- product_name: TRIM() (raw has extra whitespace e.g. " Samsung TV 55 inch ")
        trim(parsed:name::string) as product_name,

        -- category: INITCAP(LOWER()) -> Electronics, Apparel, Home Goods
        initcap(lower(parsed:category::string)) as category,

        -- sub_category: LOWER(TRIM())
        lower(trim(parsed:sub_category::string)) as sub_category,

        -- brand: INITCAP(LOWER())
        initcap(lower(parsed:brand::string)) as brand,

        -- is_available: map '1'/'YES'/'yes'/'true' -> TRUE, else FALSE
       {{ standardise_boolean("parsed:is_available::string") }} as is_available,

        -- tags: join array elements as comma-separated string
        array_to_string(parsed:tags, ',') as tags,

        -- weight_kg: CAST string -> FLOAT
        try_cast(parsed:specs:weight_kg::string as float) as weight_kg,

        -- warranty_years: CAST string -> INTEGER (source field name: warranty_yr)
        try_cast(parsed:specs:warranty_yr::string as integer) as warranty_years,

        -- cost_price: already numeric in source JSON, keep as FLOAT
        parsed:pricing:cost_price::float as cost_price,

        -- list_price: already numeric in source JSON, keep as FLOAT
        parsed:pricing:list_price::float as list_price,

        -- qty_on_hand: CAST string -> INTEGER
        try_cast(parsed:stock:qty_on_hand::string as integer) as qty_on_hand,

        -- reorder_level: CAST string -> INTEGER (source field name: reorder_lvl)
        try_cast(parsed:stock:reorder_lvl::string as integer) as reorder_level,

        -- warehouse_code: UPPER(TRIM())
        upper(trim(parsed:stock:warehouse::string)) as warehouse_code

    from filtered

)
select
    product_id,
    product_name,
    category,
    sub_category,
    brand,
    is_available,
    tags,
    weight_kg,
    warranty_years,
    cost_price,
    list_price,
    qty_on_hand,
    reorder_level,
    warehouse_code,


    round((list_price - cost_price) / nullif(list_price, 0) * 100,2) as margin_pct,
    case
        when qty_on_hand <= reorder_level then true
        else false
    end as is_low_stock

from extracted