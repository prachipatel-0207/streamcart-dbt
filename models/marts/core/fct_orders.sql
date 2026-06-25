
{{
    config(
        materialized='incremental',
        unique_key='order_line_key',
        incremental_strategy='merge',
        on_schema_change='sync_all_columns',
        cluster_by=['order_date'],
        post_hook=[
            "select system$clustering_information('{{ this }}', '(order_date)')",
            "{% if target.name == 'prod' %}grant select on {{ this }} to role prod_reader{% endif %}"
        ]
    )
}}

with

enriched as (

    select *
    from {{ ref('int_orders_enriched') }}

    {% if is_incremental() %}
    where order_date > (select max(order_date) from {{ this }})
    {% endif %}

),


channel_lookup as (

    select *
    from {{ ref('channel_mapping') }}

)

select
    {{ dbt_utils.generate_surrogate_key(['order_id', 'product_id']) }} as order_line_key,

    enriched.event_id,
    enriched.order_id,
    enriched.customer_id,
    enriched.product_id,
    enriched.order_date,
    enriched.channel,
    enriched.currency_code,
    enriched.payment_method,
    enriched.payment_status,
    enriched.quantity,
    enriched.unit_price,
    enriched.discount_pct,
    enriched.gross_amount,
    enriched.net_amount,
    enriched.customer_name,
    enriched.customer_tier,
    enriched.city,
    enriched.product_name,
    enriched.category,
    enriched.sub_category,
    enriched.brand,
    enriched.margin_pct,
    enriched.is_low_stock,

    -- channel_label, channel_group: joined in from the channel_mapping seed
    channel_lookup.channel_label,
    channel_lookup.channel_group

    {% if var('show_margin', false) %}
    ,
    enriched.margin_pct * (1 - coalesce(enriched.discount_pct, 0) / 100) as effective_margin_pct
    {% endif %}

from enriched
left join channel_lookup
    on enriched.channel = channel_lookup.channel_code